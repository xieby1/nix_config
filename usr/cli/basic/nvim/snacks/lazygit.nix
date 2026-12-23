{ ... }: {
  my.nvim.snacks.setupArgs = {
    styles = {
      lazygit = {
        width = 0; # full
        height = 0; # full
      };
    };
    lazygit.config.gui = {
      nerdFontsVersion = "";
      # Ghostty draws the cells of Neovim's terminal, even though lazygit queries libvterm.
      commitGraphStyle = "detailed";
    };
    lazygit.config.os = {
      # From the file list, quit LazyGit and open the file in the current window instead of a new tab.
      edit = ''nvim --server "$NVIM" --remote-send "q" && nvim --server "$NVIM" --remote {{filename}}'';
      # From a diff, use the same window and jump to the selected line.
      editAtLine = ''nvim --server "$NVIM" --remote-send "q" && nvim --server "$NVIM" --remote {{filename}} && nvim --server "$NVIM" --remote-send ":{{line}}<CR>"'';
    };
  };
  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    vim.keymap.set('n', '<leader>l', function() Snacks.lazygit() end)
    vim.keymap.set('n', '<leader>L', function() Snacks.lazygit.log_file() end)
  '';
}
