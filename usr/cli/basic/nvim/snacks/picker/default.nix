{ lib, ... }: let
  inherit (lib.generators) mkLuaInline;
in {
  imports = [ ./git-log ];
  nixpkgs.overlays = [(final: prev: {
    vimPlugins = prev.vimPlugins // {
      snacks-nvim = prev.vimPlugins.snacks-nvim.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          # Upstream fix: https://github.com/folke/snacks.nvim/pull/2999
          ./tags-nomagic.patch
        ];
      });
    };
  })];
  my.nvim.snacks.setupArgs = {
    picker = {
      # Always open results in the invoking window. The default main.file = true
      # skips help and other non-file buffers, unexpectedly using another window.
      main.current = true;
      ui_select = true;
      actions = mkLuaInline /*lua*/''(function()
        -- Focus the nearest picker window above (dir = -1) or below (dir = 1) by screen
        -- row, since cycle_win walks a fixed list, not screen order. Horizontal layouts
        -- have no window above or below, so there it steps through them instead. Window
        -- key specs only accept keymap options, so each direction needs its own name.
        local function focus_vertical(picker, dir)
          local cur = vim.api.nvim_get_current_win()
          local cur_row = vim.api.nvim_win_get_position(cur)[1]
          local rows = {}
          for _, win in ipairs({ picker.input.win.win, picker.preview.win.win, picker.list.win.win }) do
            if win ~= cur and vim.api.nvim_win_is_valid(win) then
              rows[win] = vim.api.nvim_win_get_position(win)[1]
            end
          end
          local best, best_dist, sideways = nil, nil, true
          for win, row in pairs(rows) do
            sideways = sideways and row == cur_row
            local dist = (row - cur_row) * dir
            if dist > 0 and (not best_dist or dist < best_dist) then
              best, best_dist = win, dist
            end
          end
          if best then
            vim.api.nvim_set_current_win(best)
          elseif sideways then
            picker:action("cycle_win")
          end
        end

        -- Snacks' preview_scroll_up/down step by the preview's 'scroll' option (half a page).
        -- These move a single line, so the Shift+Up/Down keys stay fine-grained and
        -- <c-f>/<c-b> keep their half-page step.
        local function preview_scroll_line(picker, down)
          local win = picker.preview.win
          if win:valid() then
            vim.api.nvim_win_call(win.win, function()
              vim.cmd("normal! " .. vim.keycode(down and "<C-e>" or "<C-y>"))
            end)
          end
        end

        -- Winbar counter for the list: its buffer is padded with blank lines, so line('$')
        -- is not the entry count. A winbar is a statusline expression, which can only call a
        -- global function; it evaluates with its own window current.
        _G.snacks_picker_list_pos = function()
          local win = vim.api.nvim_get_current_win()
          for _, picker in ipairs(require("snacks.picker.core.picker").get()) do
            if picker.list.win.win == win then
              return picker.list.cursor .. "/" .. picker.list:count()
            end
          end
          return ""
        end

        -- Snacks ships toggle_input and toggle_preview but no toggle_list, though
        -- Picker:toggle accepts "input"|"list"|"preview".
        local function toggle_list(picker)
          return picker:toggle("list")
        end

        -- Upstream git_restore only runs `git restore <file>`, which resets just the
        -- worktree: staged changes survive in the index and untracked entries are never
        -- restored, so <c-r> silently does nothing for them. Discard both sides from HEAD
        -- instead, and delete untracked entries. Hunk items from git_diff keep upstream.
        local function git_restore(picker)
          local upstream = require("snacks.picker.actions").git_restore
          local items = picker:selected({ fallback = true })
          local first = items[1]
          if not first or not first.status then
            return upstream(picker)
          end
          local msg = ("Discard changes to %d files?"):format(#items)
          if #items == 1 then
            local what = first.status == "??" and "Delete untracked file `%s`?" or "Discard changes to `%s`?"
            msg = what:format(Snacks.picker.util.path(first))
          end
          Snacks.picker.util.confirm(msg, function()
            -- A repo without commits has no HEAD to restore from, and there every index
            -- entry is a fresh add, so discarding it means removing the file.
            local has_head = vim.system({ "git", "rev-parse", "--verify", "--quiet", "HEAD" }, { cwd = first.cwd }):wait().code == 0
            local function run(i)
              local item = items[i]
              if not item then
                vim.schedule(function()
                  picker:refresh()
                  vim.cmd.startinsert()
                  vim.cmd.checktime()
                end)
                return
              end
              -- A rename is shown by its target, so its source path has to be restored too.
              local paths = item.rename and { item.file, item.rename } or { item.file }
              local cmd
              if item.status:sub(1, 2) == "??" then
                cmd = { "git", "clean", "-fd", "--" }
              elseif not has_head then
                cmd = { "git", "rm", "-f", "--" }
              else
                cmd = { "git", "restore", "--source=HEAD", "--staged", "--worktree", "--" }
              end
              vim.list_extend(cmd, paths)
              -- Sequential: parallel `git` calls in one repo fight over index.lock.
              vim.system(cmd, { cwd = item.cwd, text = true }, function(res)
                if res.code ~= 0 then
                  Snacks.notify.error(vim.trim(res.stderr or ""), { title = "Git" })
                end
                run(i + 1)
              end)
            end
            run(1)
          end)
        end

        return {
          toggle_list = toggle_list,
          preview_scroll_line_up = function(picker) preview_scroll_line(picker, false) end,
          preview_scroll_line_down = function(picker) preview_scroll_line(picker, true) end,
          focus_up = function(picker) focus_vertical(picker, -1) end,
          focus_down = function(picker) focus_vertical(picker, 1) end,
          git_restore = git_restore,
        }
      end)()'';
      win = {
        input = {
          keys = {
            # Scroll the preview without leaving the prompt.
            "<S-Up>" = mkLuaInline ''{ "preview_scroll_line_up", mode = { "n", "i" } }'';
            "<S-Down>" = mkLuaInline ''{ "preview_scroll_line_down", mode = { "n", "i" } }'';
            "<a-up>" = mkLuaInline ''{ "focus_up", mode = { "n", "i" } }'';
            "<a-down>" = mkLuaInline ''{ "focus_down", mode = { "n", "i" } }'';
            "<a-l>" = mkLuaInline ''{ "toggle_list", mode = { "n", "i" } }'';
          };
        };
        list = {
          keys = {
            "<S-Up>" = mkLuaInline ''{ "list_scroll_up", mode = "n" }'';
            "<S-Down>" = mkLuaInline ''{ "list_scroll_down", mode = "n" }'';
            "<a-up>" = mkLuaInline ''{ "focus_up", mode = "n" }'';
            "<a-down>" = mkLuaInline ''{ "focus_down", mode = "n" }'';
            "<a-l>" = mkLuaInline ''{ "toggle_list", mode = "n" }'';
          };
          wo = {
            # Global list window config: show ">" on cursor line as current-item indicator
            # for all picker layouts, not only the custom my_vertical preset.
            statuscolumn = "%#SnacksPickerListCursorLine#%{v:relnum==0?\">\":\" \"}%*";
            # Current entry over all entries; the input line only has filtered/total.
            winbar = "%=%{v:lua.snacks_picker_list_pos()} ";
          };
        };
        # The preview is a normal buffer, so these keys are normal mode only.
        preview = {
          keys = {
            "<a-up>" = mkLuaInline ''{ "focus_up", mode = "n" }'';
            "<a-down>" = mkLuaInline ''{ "focus_down", mode = "n" }'';
            "<a-l>" = mkLuaInline ''{ "toggle_list", mode = "n" }'';
          };
          wo = {
            # Top visible line over total, since scrolling moves the view, not the cursor
            # (so a percentage would stay at the cursor position).
            winbar = "%=%{line('w0')}/%{line('$')} ";
          };
        };
      };
      layouts = {
        # custom presets
        # Preview and list both omit `height`, so both are flexible and split the rows that
        # the input leaves. A fixed child would leave rows unclaimed once the other window is
        # toggled off, and Snacks then shrinks the whole picker to fit.
        my_vertical = {
          layout = mkLuaInline /*lua*/''{
            backdrop = false,
            box = "vertical",
            border = true,
            title = "{title} {live} {flags}",
            title_pos = "center",
            -- Top to bottom: preview, input, list. Without `reverse`, list items run
            -- downwards, so list_down matches the screen now that the list sits at the bottom.
            { win = "preview", title = "{preview}", border = "bottom" },
            { win = "input", height = 1 },
            { win = "list", border = "top" },
          }'';
          fullscreen = true;
        };
      };
      # Global Config
      # Keep the global layout behind a named preset instead of defining the
      # full layout table here. Per-source layouts (e.g. ui.select below) are
      # deep-merged with the global layout; if the global value contains layout
      # children directly, source presets inherit those children and may not
      # resolve cleanly. A preset reference lets sources override with their own
      # preset, such as the built-in "select" layout.
      layout = { preset = "my_vertical"; cycle = false; };
      # Per-source Config
      sources = {
        git_status = {
          matcher.sort_empty = true;
          sort.fields = [ "file" "idx" ];
        };
        # Config of ui.select
        select.layout.preset = "select";
        # Snacks' LSP sources opt in to jump.reuse_win = true, which moves focus to
        # a window that already shows the target file instead of replacing the
        # current buffer. Keep jumps in the current window.
        lsp_definitions.jump.reuse_win = false;
        lsp_declarations.jump.reuse_win = false;
        lsp_type_definitions.jump.reuse_win = false;
        lsp_implementations.jump.reuse_win = false;
        lsp_references.jump.reuse_win = false;
      };
    };
  };
  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    do
      function get_buffer_dir()
        local file = vim.api.nvim_buf_get_name(0)
        return file ~= "" and vim.fs.dirname(file) or nil
      end

      -- f
      vim.keymap.set('n', "<space>f", function() Snacks.picker.files({ cwd = get_buffer_dir() }) end)
      vim.keymap.set('n', "<space>F", function() Snacks.picker.files() end)
      vim.keymap.set('n', "<space>b", function() Snacks.picker.buffers() end)
      -- s
      vim.keymap.set('n', "<space>g", function() Snacks.picker.grep({ cwd = get_buffer_dir() }) end)
      vim.keymap.set('n', "<space>G", function() Snacks.picker.grep() end)
      vim.keymap.set('n', "<space>h", function() Snacks.picker.help() end)

      vim.keymap.set('n', '<space>c', function() Snacks.picker.command_history() end)
      vim.keymap.set('n', '<space>C', function() Snacks.picker.commands() end)

      vim.keymap.set('n', '<space>s', function() Snacks.picker.git_status() end)
      vim.keymap.set('n', '<space>l', function() Snacks.picker.git_log() end)
      vim.keymap.set('n', '<space>p', function() Snacks.picker.pickers() end)

      -- By pi + gpt-5.5
      -- Fuzzy recursive file insertion via Snacks picker.
      -- Alternatives not chosen:
      -- - builtin <C-x><C-f>: only completes files in the current path level.
      -- - blink.cmp path source: also current-level path completion, not recursive fuzzy pick.
      -- - fzf-lua complete_path: works, but duplicates Snacks picker functionality.
      -- - plain Snacks put action: pastes a file but does not use/replace typed prefixes.
      local function insert_file_path(base_dir)
        -- Hide blink.cmp so its path menu does not overlap the Snacks picker.
        pcall(function() require("blink.cmp").hide() end)

        local win = vim.api.nvim_get_current_win()
        local buf = vim.api.nvim_get_current_buf()
        local row, col = unpack(vim.api.nvim_win_get_cursor(win))
        local line = vim.api.nvim_get_current_line()

        -- Path-like token before the cursor, e.g. `./foo/ba`.
        local prefix = line:sub(1, col):match("[^%s'\"`{}%[%]()<>,;:]*$") or ""
        -- Directory part is preserved in inserted text; cwd resolves from the chosen base_dir.
        local dir_prefix = prefix:match("^(.*/)") or ""
        local is_absolute = dir_prefix:match("^[~/]") ~= nil
        local picker_cwd = dir_prefix ~= "" and (is_absolute and vim.fn.resolve(dir_prefix) or vim.fn.resolve(base_dir .. "/" .. dir_prefix)) or base_dir

        Snacks.picker.files({
          cwd = picker_cwd,
          confirm = function(picker, item)
            picker:close()
            if not item then
              return
            end

            -- Replace the typed prefix with the selected file path.
            local file = dir_prefix .. (item.file or item.text)
            if prefix ~= "" then
              vim.api.nvim_buf_set_text(buf, row - 1, col - #prefix, row - 1, col, {})
            end
            vim.api.nvim_win_set_cursor(win, { row, col - #prefix })
            vim.api.nvim_paste(file, true, -1)
            vim.schedule(function()
              vim.cmd.startinsert({ bang = true })
            end)
          end,
        })
      end

      vim.keymap.set("i", "<C-x><C-f>", function()
        insert_file_path(vim.fn.expand(("#%d:p:h"):format(vim.api.nvim_get_current_buf())))
      end, { desc = "Insert file path from buffer dir" })
      vim.keymap.set("i", "<C-x><C-w>", function()
        insert_file_path(vim.fn.getcwd())
      end, { desc = "Insert file path from cwd" })
    end
  '';
}
