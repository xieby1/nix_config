{ ... }: {
  my.nvim.snacks.lazygit.settings = {
    customCommands = [{
      key = "<enter>";
      context = "files";
      command = ''{{ if .SelectedFile }}P="$(git rev-parse --show-toplevel)/"{{ quote .SelectedFile.Name }}; B=$(printf %s "$P" | base64 | tr -d '\n'); nvim --server "$NVIM" --remote-expr "luaeval('_G.SnacksLazygitNvim.open_file(vim.base64.decode(_A[1]))', ['$B'])"{{ end }}'';
      output = "none";
      description = "Open file in Neovim at first diff hunk";
    }];
  };
  my.nvim.snacks.lazygit.extraLuaConfig = /*lua*/ ''
    function _G.SnacksLazygitNvim.open_file(path)
      if term_win and term_win:win_valid() then term_win:hide() end
      local win = target_main_win()
      if not win then return end
      vim.api.nvim_set_current_win(win)
      vim.cmd.edit(vim.fn.fnameescape(path))

      local buf = vim.api.nvim_get_current_buf()
      local tries = 0
      local function jump_first_hunk()
        tries = tries + 1
        if not vim.api.nvim_buf_is_valid(buf) then return end
        local hunks = require('gitsigns').get_hunks(buf)
        if hunks and #hunks > 0 then
          if vim.api.nvim_win_get_buf(win) == buf then
            local line = 1
            for _, h in ipairs(hunks) do
              local s = h.added and h.added.start
              if s and s > 0 then line = s; break end
            end
            pcall(vim.api.nvim_win_set_cursor, win, { line, 0 })
          end
        elseif tries < 40 then
          vim.defer_fn(jump_first_hunk, 50)
        end
      end
      vim.defer_fn(jump_first_hunk, 50)
    end
  '';
}
