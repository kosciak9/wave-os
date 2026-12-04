---
name: delegation
description:
  Splits work between the front (the session the user talks to), one coordinator
  thread and its subagents, so the user hears the signal without noise and every
  decision gets resolved. Use in the session the user talks to directly when
  they ask for a change, and when your brief makes you a front or the
  coordinator.
---

# Delegation

One front holds the conversation with the user. One coordinator thread plans the
work and delegates it to subagents. Read the reference for your role:

- The front, the session the user talks to or one your brief makes a front:
  [references/front.md](references/front.md)
- The coordinator, when your brief makes you one:
  [references/coordinator.md](references/coordinator.md)
