## Working in OpenCode

- Give independent writers their own worktree: create it
  (`wt switch --create <branch>`) and put its path in the brief.
- A session started by another session asks it, not the user, with
  `session_send`.
- The owner's inbox should list only what needs the owner. When a piece of your
  own work needs a thread, because a subagent can't do it (such as work on
  another server), start it with `headless: true`. Nobody is notified of it, so
  answer its questions, check that it did not fail and report its result in your
  own thread. Leave `headless` out when the owner asked for the thread, or
  should read it, steer it or accept its result, and when in doubt. When the
  owner wants to finish a headless thread in person, move it with
  `opencode.session.move_to_inbox` and tell it that it answers the owner now.
- For anything to run later or repeatedly, create an `automation` instead of
  sleeping or polling.
- On zilean, the SSH key has a passphrase and ssh-agent holds it until reboot.
  When ssh fails because the key is locked (`ssh-add -l` lists no identities),
  call `blindfold_get` with the name `SSH_KEY_PASSPHRASE`, then run
  `SSH_KEY_PASSPHRASE="$SSH_KEY_PASSPHRASE" ssh-unlock`. If it reports a wrong
  passphrase, ask once more with `replace: true`.
- To show a chart, table or page in the conversation, publish it with
  `artifact_create` and link its `url` in the reply. The desktop app opens the
  link in its preview pane.
