# Headless commit rows

`lazygit commits --path /repo` prints the current HEAD history as JSON Lines and exits without a terminal.
It reuses LazyGit's commit loader and expanded commits renderer, including its static graph, author colours, co-authors and pushed/merged status colours.
No fetch or push is performed.

```sh
lazygit commits --path /repo \
  --hash-width 8 --author-width 6 --coauthor-width 4 \
  --date-format '2006.01.02 15:04' --today-format '15:04'
```

It reads the normal LazyGit configuration, including `--use-config-file`, `--use-config-dir` and per-repository configuration.
The width and date flags override configuration for this invocation only.
Widths use display cells; zero and small widths follow LazyGit's existing rendering rules.
Dates use Go layouts and the commit's **author timestamp**, displayed in the local timezone.
`--color-scheme dark|light` overrides the configured theme; `auto` uses dark because no terminal is queried.
Normal LazyGit startup may create or migrate its configuration files.

Each row has this version-1 contract:

```json
{"version":1,"commit":"<full object ID>","text":"<untruncated searchable metadata>","columns":["<ANSI styled column>","..."],"line":"<complete ANSI styled row>"}
```

- `commit` is the full Git object ID, independent of displayed hash width.
- `text` includes the full hash, subject, author, co-authors, decorations and displayed date.
- `columns` are ordered rendered strings with JSON-escaped ANSI SGR colours, even when stdout is a pipe.
  Columns that are empty across all rows are already removed.
  Use `line` for the final padded layout.
  Column meanings and visual styling follow LazyGit and are not fixed schema fields.
- `line` is the complete row assembled by LazyGit's own column-layout helper, with empty columns removed and alignment applied.
  Use it to reproduce the commits view without implementing column layout.
- `version` changes if the structural contract changes; consumers should reject unsupported versions and tolerate additional fields.

All history reachable from HEAD is loaded, just as an expanded fully loaded commit view.
The graph uses normal author colours and has no selection-dependent emphasis.
In automatic graph style, portable box-drawing symbols are used; explicitly configured detailed symbols are honoured.
`--filter path` uses LazyGit's file history loader and disables its graph, matching LazyGit's native filtered view.
An unborn branch emits no rows.
Detached HEAD and linked worktrees are supported.
Diagnostics go to stderr; failures return nonzero.
`lazygit log` still opens the interactive commits panel.

The implementation stays inside the LazyGit package as `commits/main.patch`, composed with the co-author patch.
`test.py` runs against the built executable without a TTY, with isolated configuration and temporary repositories.
