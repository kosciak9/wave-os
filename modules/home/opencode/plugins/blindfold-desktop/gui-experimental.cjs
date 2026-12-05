// Answers opencode-blindfold secret requests from every server OpenCode Desktop lists, not only the
// app's own server. The blindfold GUI shipped with the plugin subscribes to `ctx.client` alone, which
// is the desktop app's own server; a session on a server added in Settings > Servers therefore never
// reaches it and blindfold reports that no TUI responded. This plugin mirrors the plugin's RPC and
// dialog on each other server while leaving the app's own one to the original GUI.
//
// It is a prebuilt CommonJS GUI entry: OpenCode Desktop provides @opencode/plugin/gui,
// @opencode/plugin/rpc and solid-js to it at runtime.

const { Plugin, createKeyed } = require("@opencode/plugin/gui");
const { Rpc } = require("@opencode/plugin/rpc");
const { createRoot, getOwner, onCleanup } = require("solid-js");

// The contract published by opencode-blindfold 0.5.1 (dist/rpc.js).
const request = {
  type: "object",
  properties: { requestID: { type: "string" } },
  required: ["requestID"],
  additionalProperties: false,
};
const reply = {
  type: "object",
  properties: { accepted: { type: "boolean" } },
  required: ["accepted"],
  additionalProperties: false,
};
const Blindfold = Rpc.define({
  id: "blindfold",
  methods: {
    submit: {
      input: {
        type: "object",
        properties: {
          requestID: { type: "string" },
          value: { type: "string", minLength: 1 },
        },
        required: ["requestID", "value"],
        additionalProperties: false,
      },
      output: reply,
    },
    ack: { input: request, output: reply },
    cancel: { input: request, output: reply },
  },
  events: {
    requested: {
      schema: {
        type: "object",
        properties: {
          requestID: { type: "string" },
          sessionID: { type: "string" },
          name: { type: "string" },
          reason: { type: "string" },
        },
        required: ["requestID", "sessionID", "name", "reason"],
        additionalProperties: false,
      },
    },
    resolved: { schema: request },
  },
});

// Where the secret goes. A display name alone is ambiguous when two servers share one, and a host
// alone is ambiguous when they share a proxy, so the origin and base path go with it. Credentials,
// query and fragment never show.
function serverLabel(server) {
  let target;
  try {
    const url = new URL(server.url);
    target = `${url.host}${url.pathname}`.replace(/\/+$/, "");
  } catch {
    return server.name;
  }
  if (server.name === target || server.name === server.id) return target;
  return `${server.name} (${target})`;
}

module.exports.default = Plugin.define({
  setup(ctx) {
    // One dialog at a time: a request from a second server waits for the first.
    let queue = Promise.resolve();
    function serial(task) {
      const next = queue.then(task, task);
      queue = next.catch(() => undefined);
      return next;
    }

    const root = getOwner();

    // A restarted or re-authenticated server keeps its id but gets a new client: follow that, and
    // `connected`, so the subscriptions move to the new controller instead of staying on a dead one.
    const generations = new WeakMap();
    let nextGeneration = 0;
    function generationOf(client) {
      let generation = generations.get(client);
      if (generation === undefined) {
        generation = ++nextGeneration;
        generations.set(client, generation);
      }
      return generation;
    }

    const key = () =>
      ctx.servers
        .list()
        .map((id) => {
          const server = ctx.servers.get(id);
          if (server === undefined) return `${id}:missing`;
          const ours =
            server.builtin || server.local || server.client === ctx.client;
          return `${id}:${generationOf(server.client)}:${server.connected ? 1 : 0}:${ours ? 1 : 0}`;
        })
        .join("|");

    // One slot per added server and client generation. It holds the acknowledged requests and the
    // dialog, which outlive both a rerun of the keyed block and a dropped event stream.
    const slots = new Map();
    // The desktop app's own server: blindfold's GUI already listens there, and blindfold accepts
    // every ack while a request is pending, so a second listener would open a second dialog. `local`
    // also covers the same server added back as a loopback URL.
    const isOwn = (server) =>
      server.builtin || server.local || server.client === ctx.client;

    onCleanup(() => {
      for (const slot of slots.values()) slot.close();
      slots.clear();
    });

    createKeyed(key, () => {
      const seen = new Set();

      for (const id of ctx.servers.list()) {
        const server = ctx.servers.get(id);
        if (server === undefined || isOwn(server)) continue;
        seen.add(id);
        const signature = generationOf(server.client);
        let slot = slots.get(id);
        if (slot !== undefined && slot.signature !== signature) {
          // The server restarted: the requests acknowledged on the old client went with it.
          slot.close();
          slots.delete(id);
          slot = undefined;
        }
        if (slot === undefined) {
          // Nothing to listen to until it connects; connecting reruns this block.
          if (!server.connected) continue;
          slot = openSlot(server, signature);
          if (slot === undefined) continue;
          slots.set(id, slot);
        }
        // A dropped stream releases the listeners; the reconnect asks the server which of the
        // acknowledged requests still wait, and only those keep their dialog.
        slot.sync(server.connected);
      }

      for (const [id, slot] of slots) {
        if (seen.has(id)) continue;
        slot.close();
        slots.delete(id);
      }
    });

    function openSlot(server, signature) {
      let rpc;
      try {
        rpc = server.client.rpc(Blindfold);
      } catch {
        return undefined;
      }

      let owner;
      let disposeSlot;
      // The dialogs belong to this slot's root, not to the listeners, which are renewed after a
      // reconnect while an already acknowledged request stays answerable.
      createRoot((dispose) => {
        disposeSlot = dispose;
        owner = getOwner();
      }, root);

      // Requests this window acknowledged on this server and has not answered yet, with the
      // location the reply must name.
      const pending = new Map();
      // The dispose of each open dialog, by request. Disposing closes the dialog.
      const dialogs = new Map();
      let listeners;
      // A stream that dropped with requests still waiting needs its stale dialogs sorted out when
      // the listeners come back.
      let resuming = false;

      function sync(connected) {
        if (!connected) {
          unlisten();
          return;
        }
        if (listeners !== undefined) return;
        listeners = {
          requested: rpc.events.on("requested", onRequested),
          resolved: rpc.events.on("resolved", onResolved),
        };
        if (!resuming) return;
        resuming = false;
        // A `resolved` may have been emitted while the stream was down. blindfold accepts an ack
        // only while the request still waits, so asking again finds the stale ones.
        for (const [requestID, entry] of [...pending]) {
          void rpc.ack({ requestID }, entry.options).then(
            (answer) => {
              if (answer.accepted || !pending.delete(requestID)) return;
              closeDialog(requestID);
            },
            () => undefined,
          );
        }
      }

      function unlisten() {
        if (listeners === undefined) return;
        listeners.requested();
        listeners.resolved();
        listeners = undefined;
        resuming = pending.size > 0;
      }

      function onRequested(event) {
        const ask = event.data;
        const requestID = ask.requestID;
        // Calls must name the event's location, or the server cannot route them to the plugin
        // instance that asked.
        const options = { location: event.location };
        // Known before the ack: a `resolved` or a teardown that lands while it is in flight leaves
        // the request out, and no dialog opens for it.
        pending.set(requestID, { ask, options });
        void (async () => {
          let accepted = false;
          try {
            accepted = (await rpc.ack({ requestID }, options)).accepted;
          } catch {
            accepted = false;
          }
          if (!accepted || !pending.has(requestID)) {
            pending.delete(requestID);
            return;
          }
          try {
            // Only the wait for the dialog is serialized; the reply below does not hold the queue
            // for the dialogs of other servers.
            const answer = await serial(async () => {
              if (!pending.has(requestID)) return { skipped: true };
              const value = await prompt(ask);
              if (!pending.has(requestID)) return { skipped: true };
              return { value };
            });
            // Claimed only now: a `resolved` or a teardown that landed while the queue moved on
            // has already taken the request, and answering it would be a reply to nothing.
            if (answer.skipped || !pending.delete(requestID)) return;
            if (answer.value === undefined) {
              try {
                await rpc.cancel({ requestID }, options);
              } catch {
                ctx.toast.show({
                  variant: "error",
                  title: `Could not cancel the request for ${ask.name}.`,
                });
              }
              return;
            }
            if (
              !(await rpc.submit({ requestID, value: answer.value }, options))
                .accepted
            ) {
              fail(ask);
              return;
            }
            ctx.toast.show({
              variant: "success",
              title: `Secret ${ask.name} stored.`,
            });
          } catch {
            fail(ask);
          }
        })();
      }

      function onResolved(event) {
        const requestID = event.data.requestID;
        pending.delete(requestID);
        closeDialog(requestID);
      }

      function fail(ask) {
        ctx.toast.show({
          variant: "error",
          title: `Could not send secret ${ask.name}.`,
        });
      }

      function closeDialog(requestID) {
        const disposeDialog = dialogs.get(requestID);
        dialogs.delete(requestID);
        disposeDialog?.();
      }

      function prompt(ask) {
        return new Promise((resolve) => {
          createRoot((disposeDialog) => {
            dialogs.set(ask.requestID, disposeDialog);
            const done = (value) => {
              dialogs.delete(ask.requestID);
              resolve(value);
            };
            // Called here, synchronously, so the dialog belongs to this root: disposing the root
            // closes it when the request is resolved elsewhere or the server goes away.
            let waiting;
            try {
              waiting = ctx.dialogs.prompt({
                title: `Enter ${ask.name}`,
                // A secret has a destination: say which server receives the value, since several
                // servers may ask for the same name.
                description: `${ask.reason}\n\nServer: ${serverLabel(server)}`,
                placeholder: "Secret value",
                secret: true,
                submit: "Save",
              });
            } catch {
              done(undefined);
              return;
            }
            waiting.finally(disposeDialog).then(done, () => done(undefined));
          }, owner);
        });
      }

      function close() {
        unlisten();
        // Cleared first: a dialog closing below must not answer a request this slot drops.
        pending.clear();
        for (const requestID of [...dialogs.keys()]) closeDialog(requestID);
        disposeSlot();
      }

      return { signature, sync, close };
    }
  },
});
