# Cloud code review brief

What this repository is, and what to watch for in it. Everything else - what PR
context is available, how to post a review, what makes a finding worth raising,
comment hygiene, PR-description shape, the versioning mechanism - comes from the
review workflow's runtime notes. Don't restate it here: this file is read first,
so a stale copy would silently override the current text.

## What this repo is

`ghul-agent` is a simple coding agent, written in ghūl. `src/` is a source
library: a project names this repository in its `ghul-project.json`, and `ghul`
compiles the library into the program. A release is a git tag. `command/` is the
program for Linux, and uses the library as any other project does.

`src/model/` has the library's own types for a model's requests and replies.
`src/messages/` maps them to the format of Anthropic's Messages API. `src/files/`
has the tools that use files, and the rules for where they can.

## What to watch for here

- **The agent writes only in the folders that the user lists**, and edits don't
  ask first, so this is the only limit on them. `FOLDERS` decides which paths are
  allowed, and `LINUX_FILES` opens each file so that a link, or another program
  that changes a folder, can't lead out of them. Reading is limited in the same
  way, and never includes hidden files.
- **The user sees every change, and can undo it.** Undo doesn't overwrite what
  someone else has changed since.
- **Only `src/messages/` names a field of the wire format.** The loop and the
  tools use the types in `src/model/`, so that another format is another
  implementation of `Model`.
- **A conversation only grows.** What was sent before goes again unchanged, with
  the parts of a reply that the library doesn't know. Every call gets a result.
- **A call runs only if the whole reply arrived** and the model ended it to wait
  for the call.
- **Text from a model or a file can't control the terminal.**
- **What the library needs of the system** goes through a trait: `Files`,
  `Transport` and `Display`. The library itself doesn't open files or use the
  network, so that a program for another system can use it.
- **A key is never printed**, and goes only to the address that the user gave.
- **The README stays true**, its table of options above all.

## Versioning

Major means a consumer's existing program stops compiling. Minor means
additions. Patch is a fix that a correct program can't tell apart.

Before 1.0.0, the interface isn't stable yet, so a change that stops a consumer's
program from compiling raises the minor version, and the PR description says
what consumers have to change.
