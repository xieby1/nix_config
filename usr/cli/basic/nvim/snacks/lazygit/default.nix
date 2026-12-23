{ pkgs, ... }:
let
  # Loaded after ~/.config/lazygit/config.yml only when lazygit runs inside Neovim (via LG_CONFIG_FILE),
  # so native lazygit keeps its stock <enter>. Kept out of Snacks' lazygit.config because Snacks' minimal
  # YAML writer cannot serialize a list of tables (customCommands).
  nvimLazygitConfig = (pkgs.formats.yaml { }).generate "lazygit-nvim.yml" {
    customCommands = [
      {
        key = "<enter>";
        context = "files";
        command = ''{{ if .SelectedFile }}P="$(git rev-parse --show-toplevel)/"{{ quote .SelectedFile.Name }}; B=$(printf %s "$P" | base64 | tr -d '\n'); nvim --server "$NVIM" --remote-expr "luaeval('_G.SnacksLazygitNvim.open_file(vim.base64.decode(_A[1]))', ['$B'])"{{ end }}'';
        output = "none";
        description = "Open file in Neovim at first diff hunk";
      }
      {
        key = "<enter>";
        context = "commits";
        command = ''{{ if .SelectedCommit }}nvim --server "$NVIM" --remote-expr "luaeval('_G.SnacksLazygitNvim.open_commit(_A[1])', ['{{ .SelectedCommit.Hash }}'])"{{ end }}'';
        output = "none";
        description = "Open commit diff in Neovim (gitsigns)";
      }
    ];
    # Native Enter (drill into commit files / focus diff) stays available on I and <enter> outside files/commits.
    keybinding.universal.goInto = [ "<enter>" "I" ];
  };
in
{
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
    local extra_config = '${nvimLazygitConfig}'
    local M = {}
    _G.SnacksLazygitNvim = M

    local cfg_dir = (vim.env.XDG_CONFIG_HOME or (vim.env.HOME .. '/.config')) .. '/lazygit'
    local files = {}
    if vim.uv.fs_stat(cfg_dir .. '/config.yml') then
      table.insert(files, cfg_dir .. '/config.yml')
    end
    table.insert(files, extra_config)
    vim.env.LG_CONFIG_FILE = table.concat(files, ',')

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

    function M.open_file(path)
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

    vim.keymap.set('n', '<leader>l', function() Snacks.lazygit() end)
    vim.keymap.set('n', '<leader>L', function() Snacks.lazygit.log_file() end)
  '';
}
