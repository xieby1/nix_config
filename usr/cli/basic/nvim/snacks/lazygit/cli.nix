{ pkgs, ... }:
let
  entryLua = pkgs.writeText "snacks-lazygit-shell-entry.lua" /*lua*/ ''
    local term = Snacks.lazygit()
    if not (term and term.buf) then
      return
    end
    -- Only the initial viewer session quits Neovim on lazygit exit; once <enter>
    -- (or a toggle) hands over to the main window, lazygit q's only quit lazygit.
    local close_on_exit = true
    local orig_hide = term.hide
    term.hide = function(self, ...)
      close_on_exit = false
      return orig_hide(self, ...)
    end
    -- Match by pattern: Snacks wipes the buffer in its own TermClose handler, which
    -- drops buffer-local autocmds before non-grouped callbacks can run.
    local term_buf = term.buf
    vim.api.nvim_create_autocmd("TermClose", {
      pattern = "term://*",
      callback = function(ev)
        if ev.buf == term_buf and close_on_exit then
          vim.schedule(function()
            vim.cmd("confirm qa")
          end)
        end
      end,
    })
    -- Snacks maps normal-mode q to hide; route it through lazygit's own quit instead.
    vim.keymap.set("n", "q", function()
      local chan = vim.bo[term_buf].channel
      if chan and chan > 0 then
        vim.api.nvim_chan_send(chan, "q")
      end
    end, { buffer = term_buf, nowait = true })
  '';
in
{
  # A zsh function is invisible to child processes, so Snacks spawning `lazygit`
  # still resolves the real binary rather than recursing into this entry point.
  programs.zsh.initContent = /*zsh*/ ''
    function lazygit() {
      if (( $# > 0 )); then
        command lazygit "$@"
        return
      fi
      if [[ -n "$NVIM" ]]; then
        command nvim --server "$NVIM" --remote-expr "execute('lua Snacks.lazygit()')" >/dev/null
        return
      fi
      command nvim -c "luafile ${entryLua}"
    }
  '';
}
