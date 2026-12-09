## Working in OpenCode

- Give independent writers their own worktree: create it
  (`wt switch --create <branch>`) and put its path in the brief.
- A session started by another session asks it, not the user, with
  `session_send`.
- For anything to run later or repeatedly, create an `automation` instead of
  sleeping or polling.
- On zilean, the SSH key has a passphrase and ssh-agent holds it until reboot.
  When ssh fails because the key is locked (`ssh-add -l` lists no identities),
  call `blindfold_get` with the name `SSH_KEY_PASSPHRASE`, then run
  `SSH_KEY_PASSPHRASE="$SSH_KEY_PASSPHRASE" ssh-unlock`. If it reports a wrong
  passphrase, ask once more with `replace: true`; on any other failure, tell the
  user. Never ask for the passphrase in the chat.
- When blindfold reports that no OpenCode TUI or Desktop responded, get a
  one-time link from the user the way its error says and call it again with
  `link`.
- To show a chart, table or page in the conversation, publish it with
  `artifact_create` and link its `url` in the reply. The desktop app opens the
  link in its preview pane.
