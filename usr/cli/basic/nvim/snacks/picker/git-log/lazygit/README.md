# LazyGit rows in Snacks

The ordinary `git_log` picker runs the packaged `lazygit commits` command once per finder load.
LazyGit supplies the full commit ID, searchable metadata and final ANSI-styled line.
`main.lua` converts SGR colours/styles into Neovim highlights; Snacks keeps its normal list, selection, Git-show preview and checkout action.
Filtering and reordering do not regenerate or hide the static graph.
Live `git log -S` search is disabled for this source; prompt search filters the exported metadata.

The parent module passes its independent author/co-author widths and date layouts explicitly.
Graph placement, author colours, decorations and pushed/merged status colours follow LazyGit's renderer.
Dates therefore use LazyGit's author timestamp; file and line history retain the original Snacks formatter and committer timestamps.
The former fixed commit icon is replaced by LazyGit's graph beside the subject.

`test.lua` checks the real picker in an isolated terminal using temporary merge history.
It verifies exported row identity/order, graph text, ANSI conversion, theme reload, preview and co-author filtering.
The adjacent parent `test.lua` covers the retained file/line history renderer.
