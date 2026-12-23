{
  customCommand = {
    key = "<enter>";
    context = "commits";
    command = ''{{ if .SelectedCommit }}nvim --server "$NVIM" --remote-expr "luaeval('_G.SnacksLazygitNvim.open_commit(_A[1])', ['{{ .SelectedCommit.Hash }}'])"{{ end }}'';
    output = "none";
    description = "Open commit diff in Neovim (gitsigns)";
  };
  lua = /*lua*/ ''
    function M.open_commit(hash)
      if term_win and term_win:win_valid() then term_win:hide() end

      -- Close stale panels in this tab before wiping their buffers (names include tab id).
      local cur_tab = vim.api.nvim_get_current_tabpage()
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(cur_tab)) do
        local b = vim.api.nvim_win_get_buf(w)
        if vim.api.nvim_buf_get_name(b):find('^gitsigns%-diff://') then
          if #vim.api.nvim_tabpage_list_wins(cur_tab) > 1 then
            pcall(vim.api.nvim_win_close, w, true)
          end
          pcall(vim.api.nvim_buf_delete, b, { force = true })
        end
      end

      local win = target_main_win()
      if not win then return end
      vim.api.nvim_set_current_win(win)

      -- gitsigns.diff calls tabnew() after its async git read unless the current window is an
      -- empty startup buffer. Suppress just that call so the diff reuses this window and tab.
      local orig_buf = vim.api.nvim_win_get_buf(win)
      local orig_bufhidden = vim.bo[orig_buf].bufhidden
      local cleaned = false
      local function cleanup()
        if cleaned then return end
        cleaned = true
        vim.cmd.tabnew = nil
        if vim.api.nvim_buf_is_valid(orig_buf) then
          pcall(function() vim.bo[orig_buf].bufhidden = orig_bufhidden end)
        end
      end
      vim.cmd.tabnew = function() vim.cmd.tabnew = nil end

      require('gitsigns').diff(hash, nil, { commit = true, unified = true }, cleanup)
      vim.defer_fn(cleanup, 5000)
    end
  '';
}
