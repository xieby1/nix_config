{ pkgs, lib, config, ... }:
let
  files = import ./files.nix;
  commits = import ./commits.nix;
  nvim_yml = (pkgs.formats.yaml {}).generate "lazygit-nvim-config" config.my.nvim.snacks.lazygit.settings;
in
{
  imports = [ ./cli.nix ];

  options = {
    my.nvim.snacks.lazygit.extraLuaConfig = lib.mkOption {
      default = "";
      type = lib.types.lines;
    };
    my.nvim.snacks.lazygit.settings = lib.mkOption {
      default = {};
      type = (pkgs.formats.yaml {}).type;
    };
  };
  config = {
    my.nvim.snacks.extraLuaConfig = /*lua*/ ''
      do
        -- Loaded after ~/.config/lazygit/config.yml only when lazygit runs inside Neovim (via LG_CONFIG_FILE),
        -- so native lazygit keeps its stock <enter>. Kept out of Snacks' lazygit.config because Snacks' minimal
        -- YAML writer cannot serialize a list of tables (customCommands).
        local cfg_dir = (vim.env.XDG_CONFIG_HOME or (vim.env.HOME .. '/.config')) .. '/lazygit'
        local files = {}
        if vim.uv.fs_stat(cfg_dir .. '/config.yml') then
          table.insert(files, cfg_dir .. '/config.yml')
        end
        table.insert(files, '${nvim_yml}')
        vim.env.LG_CONFIG_FILE = table.concat(files, ',')

        ${config.my.nvim.snacks.lazygit.extraLuaConfig}
      end
    '';
    home.file.".config/lazygit/nvim.yml" = {
      enable = config.my.nvim.snacks.lazygit.settings != { };
      source = nvim_yml;
    };
  };

  config.my.nvim.snacks.lazygit.settings = {
    customCommands = files.customCommands ++ commits.customCommands;
    # Native Enter (drill into commit files / focus diff) stays available on I and <enter> outside files/commits.
    keybinding.universal.goInto = [ "<enter>" "I" ];
  };

  config.my.nvim.snacks.setupArgs = {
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
  config.my.nvim.snacks.lazygit.extraLuaConfig = /*lua*/ ''
    local M = {}
    _G.SnacksLazygitNvim = M

    local term_win = nil -- snacks.win for the lazygit terminal
    local main_win = nil

    local function is_panel_win(win)
      local buf = vim.api.nvim_win_get_buf(win)
      return vim.bo[buf].filetype == "gitsigns-diff"
          or vim.api.nvim_buf_get_name(buf):find('^gitsigns%-diff://') ~= nil
    end

    local function is_main_win(win)
      return vim.api.nvim_win_is_valid(win)
          and vim.api.nvim_win_get_config(win).relative == ""
          and not is_panel_win(win)
    end

    local function target_main_win()
      if main_win and is_main_win(main_win) then
        return main_win
      end
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if is_main_win(win) and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == "" then
          main_win = win
          return win
        end
      end
      return nil
    end

    -- Reuse Snacks' terminal registry (which cleans up exited terminals on TermClose) so
    -- toggling lazygit preserves the session instead of spawning a fresh process.
    require('snacks').config.lazygit.override = function(cmd, s_opts)
      if is_main_win(vim.api.nvim_get_current_win()) then
        main_win = vim.api.nvim_get_current_win()
      end
      local term_opts = vim.deepcopy(s_opts)
      term_opts.override = nil -- prevent Snacks.terminal.get from recursing into this override
      local term, created = Snacks.terminal.get(cmd, term_opts)
      term_win = term
      if not created and term:win_valid() then
        term:hide()
        local win = target_main_win()
        if win then vim.api.nvim_set_current_win(win) end
        return term
      end
      term:show()
      term:focus()
      return term
    end

    ${files.lua}
    ${commits.lua}
    vim.keymap.set('n', '<leader>l', function() Snacks.lazygit() end)
    vim.keymap.set('n', '<leader>L', function() Snacks.lazygit.log_file() end)
  '';
}
