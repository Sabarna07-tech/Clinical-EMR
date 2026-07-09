# Task prompt archive

This directory is a historical archive of the task prompts used to build out
PulseDesk. Each file is the brief that drove one focused unit of work — a
security fix, a phase of the cloud migration, a refactor — and typically states
its own goal, constraints, tests, acceptance criteria, and a stopping point.

They are **process artifacts, not product documentation**. They describe the
repository as it looked when each task was written, so anything they say about
file layout, test counts, or behavior may since have been superseded. Do not
treat them as a source of truth about how the system works today; read
[`../ARCHITECTURE.md`](../ARCHITECTURE.md) for that, and
[`../IMPLEMENTATION_STATUS.md`](../IMPLEMENTATION_STATUS.md) for what is built.

They are kept because the reasoning is useful: a prompt records why a change was
scoped the way it was, and which trade-offs were accepted at the time. A couple
of them also record decisions that were deliberately *not* taken, which is
usually the part that gets lost.

Git history is the authority on what actually shipped.
