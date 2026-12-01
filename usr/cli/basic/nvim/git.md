# Replacing lazygit with Snacks git pickers + gitsigns <!-- 2026.12.01 pi + deepseek -->

Coverage notes for deciding whether Snacks pickers (`snacks.nvim` 2.31.0), gitsigns and vim-fugitive can replace `lazygit`.
Verified against the installed plugin sources: `lua/snacks/picker/config/sources.lua`, `lua/snacks/picker/actions.lua`, `lua/snacks/picker/source/git.lua`, and the gitsigns mappings in the generated `init.lua`.

Short answer: for status → diff → stage → log → blame, yes, and mostly better.
For rebase/squash, conflict resolution, stash juggling and undo, no — Snacks has no such actions at all.

## Coverage

| Task | Tool | Verdict |
| --- | --- | --- |
| All changes incl. staged/untracked, per-file stage/unstage | `git_status` `<Tab>`, `<c-r>` discards (see `snacks/picker/default.nix`) | parity |
| Hunk-level stage/unstage/restore, staged vs unstaged | `git_diff` (`staged = true` for the index side) | better than lazygit |
| Line-level staging | gitsigns visual `stage_hunk` (`<leader>hs`) | better |
| Commit history, branch/tag decorations | `git_log` + `git_show` preview | parity |
| File history, per-line history, pickaxe search (`-S`) | `git_log_file`, `git_log_line`, `git_log` prompt | lazygit has no equivalent |
| Branches: list/checkout/create/delete | `git_branches` (`git_checkout`, `git_branch_add`, `git_branch_del`) | parity |
| Stash: list + apply | `git_stash`, confirm = `git_stash_apply` | partial |
| Committing, amend, push/pull/fetch, drag-to-commit | — | absent (use fugitive `:Git commit`, `:Git push`) |
| Interactive rebase / squash / fixup / drop / cherry-pick / revert / reset | — | absent (use fugitive `:Git rebase -i`) |
| Merge-conflict panel, per-side picks | — | absent (use fugitive `:Gdiffsplit`) |
| Stash drop/pop, reflog, bisect, worktree, submodule | — | absent |

Exactly six git actions exist in this Snacks version: `git_stage`, `git_restore`, `git_stash_apply`, `git_checkout`, `git_branch_add`, `git_branch_del`.

`git_log` ships with `confirm = "git_checkout"`, so Enter checks out the commit (detached HEAD) instead of opening it the way lazygit does.
Rebind that before using the picker daily.

## Co-author display

The lazygit co-author patch (`../git/lazygit/co-author/`) is the only non-default behaviour in that config, and it does not port to configuration.
`snacks/picker/source/git.lua` hardcodes `--pretty=format:%h %s (%ch) <%an>` and parses exactly that shape (`^(%S+) (.*) %((.*)%) <(.*)>$`), so trailers cannot be added from picker options.
Showing co-authors per row in `git_log` needs a patch to `source/git.lua` + `format.lua`; today they are only visible in the commit preview body.

## Recommendation

Demote lazygit rather than replace it.
Use `git_status`, `git_diff` and `git_log*` with gitsigns as the default for daily triage and staging, since they are better at the most frequent work: hunk/line staging with previews, and file/line history.
Keep lazygit for the flows Snacks has nothing for: guided interactive rebase/squash, conflict resolution, stash and undo (its reflog-based undo is the hard-to-replace part).

A full replacement is feasible if drop maintenance of the lazygit package matters more than those flows: add a commit action (`:Git commit`), keys for push/pull, use `:Git rebase -i <base>` (the todo file opens in the editor) and `:Gdiffsplit` for conflicts.
That is roughly 30-60 lines of keymaps plus habits, and it trades the lazygit co-author patch for a Snacks one.
