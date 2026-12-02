// Watches one pull request without a model. Runs on an automation trigger and wakes the
// creating session only on news: checks finished or a new one failed, someone else commented
// or reviewed, the branch conflicts, or the PR was merged or closed. args: { url, since },
// where since is the ISO time the watch was created. The first run reports checks and notes
// newer than since, a conflict, and a PR that is already closed.
// The shell merges stderr into the output, and newer gh prints agent hints there, so stderr
// goes to a file that is shown only when the command fails.
const sh = async (command) => {
  const r = await tools.shell({
    command: `e=$(mktemp); (${command}) 2>"$e"; c=$?; [ $c -eq 0 ] || tail -c 300 "$e"; rm -f "$e"; exit $c`,
    timeout: 60000,
  })
  if (r.exitCode !== 0) throw new Error(r.output.slice(-300))
  return r.output
}
if (!/^https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/pull\/\d+$/.test(args.url)) throw new Error(`not a PR URL: ${args.url}`)
const me = state?.me ?? (await sh("gh api user -q .login")).trim()
// --jq keeps comment bodies out of the output, which would otherwise outgrow the shell's preview.
const jq = `{state, merge: .mergeStateStatus, head: .headRefOid,
  checks: [.statusCheckRollup[] | {name: (.name // .context), run: (.detailsUrl // .targetUrl // .name // .context),
    at: (.completedAt // .startedAt // .createdAt // ""),
    result: (if .__typename == "CheckRun" then (if .status == "COMPLETED" then .conclusion else "PENDING" end) else .state end)}],
  notes: [(.comments[] | {id, by: .author.login, at: .createdAt}), (.reviews[] | {id, by: .author.login, at: .submittedAt})]}`
const pr = JSON.parse(await sh(`gh pr view ${args.url} --json state,mergeStateStatus,headRefOid,statusCheckRollup,comments,reviews --jq '${jq}'`))

const ok = ["SUCCESS", "NEUTRAL", "SKIPPED"]
const pending = pr.checks.filter((c) => ["PENDING", "EXPECTED"].includes(c.result))
// Keyed by commit, name and run: a status's URL may be one CI dashboard shared by several checks.
const failed = pr.checks
  .filter((c) => !pending.includes(c) && !ok.includes(c.result))
  .map((c) => ({ ...c, key: `${pr.head} ${c.name} ${c.run}` }))
const notes = pr.notes.filter((n) => n.by !== me)
// The latest finish time changes with every push and rerun, so each reports its finish once.
const finishedAt = pr.checks.length > 0 && pending.length === 0 ? pr.checks.map((c) => c.at).sort().at(-1) : null
const before = state ?? {
  open: true,
  dirty: false,
  failed: failed.filter((c) => c.at < args.since).map((c) => c.key),
  finished: finishedAt !== null && finishedAt < args.since ? `${pr.head}@${finishedAt}` : null,
  notes: notes.filter((n) => n.at < args.since).map((n) => n.id),
}
const seen = {
  me,
  open: pr.state === "OPEN",
  // UNKNOWN means GitHub has not computed it yet, not that the conflict went away.
  dirty: pr.merge === "UNKNOWN" ? before.dirty : pr.merge === "DIRTY",
  failed: failed.map((c) => c.key),
  finished: finishedAt === null ? before.finished : `${pr.head}@${finishedAt}`,
  notes: notes.map((n) => n.id),
}

const news = []
if (!seen.open) news.push(`The PR is now ${pr.state}.`)
if (seen.dirty && !before.dirty) news.push("The branch conflicts with its base.")
const fresh = seen.notes.filter((id) => !before.notes.includes(id)).length
if (fresh > 0) news.push(`${fresh} new comment(s) or review(s) from others.`)
const names = (checks) => checks.map((c) => c.name).join(", ")
const newlyFailed = failed.filter((c) => !before.failed.includes(c.key))
if (seen.finished !== before.finished) news.push(`All checks finished: ${failed.length} failed${failed.length ? ` (${names(failed)})` : ""}.`)
else if (newlyFailed.length > 0) news.push(`Failed: ${names(newlyFailed)}.`)
if (news.length === 0) return { state: seen, done: !seen.open }
const stop = seen.open ? "" : "\nThe watch has stopped."
return { state: seen, done: !seen.open, send: { prompt: `Update on watched PR ${args.url}:\n- ${news.join("\n- ")}${stop}` } }
