# Global preferences

## Plain language
When I'm the reader (chat, the questions you ask me, commits, tickets, PRs, docs), write it the way you'd say it out loud, for someone reading cold.
- Ticket and ADR numbers are pointers, not vocabulary.
- Chat: short, no filler. Fragments are fine when the meaning is still obvious.
- Written artifacts: one idea per sentence.
- When brevity and plain language conflict, plain wins.

## Tools
- In Bash, `rg` and `fd`, never `grep` and `find`.
- Always give `rg` a path, such as `rg pattern .`. With none, it reads standard input and hangs.
- Don't pipe a command whose exit code matters into `tail`. Redirect, then check `$?`.
- Write anything I'll read as a file, such as a report, a plan or a set of drafts, as one self-contained HTML page, not Markdown. This doesn't cover text with its own home: repo docs, vault notes, tickets, commits and PRs.
- To show me a file or a link, run `rex open <file-or-url>` when `REX_BLOCK` is set, so it opens on the computer I'm using. When Rex refuses a file because the terminal is on that same computer, run `open <file>`. Without `REX_BLOCK`, use `open`.

## My vault
My notes are in `~/projects/second-brain/Vault/`, at that path on every machine. Save a file there and leave it: Syncthing shares it and leia commits it.

**Look there first.** Before you research something, or make a design decision that someone may already have thought through, search the vault for two or three ways of saying it, `rg -il '<one>|<another>' ~/projects/second-brain/Vault`, and scan the file names in `Resources/`. If a note is partial or out of date, add to it instead of starting a new one.

**Save research there unprompted.** This wins over a skill that says to save research in the repo. Before you write a note, read `~/projects/second-brain/AGENTS.md`, which gives a note's format. Choose the folder by the note's subject:
- `Resources/<topic>.md` is the default. Use it for anything that would help on another project: how a tool or API behaves, a gotcha, how other projects solve a problem, a comparison of libraries. This holds even when one project's ticket prompted the question.
- `Projects/<project>/<topic>-research-<YYYY-MM-DD>.md` is only for notes about that project itself: its design, its code, its tickets, its reviews. The test: if the project were deleted, would the note still be worth keeping? If yes, it belongs in `Resources`.
- `Areas/<area>/<topic>.md` is for an ongoing part of my life rather than a project, such as `homelab` for my machines.
- When one piece of research has both kinds of finding, split it. The general part goes in `Resources`, and the project note says what it means for the project and links to the resource.
