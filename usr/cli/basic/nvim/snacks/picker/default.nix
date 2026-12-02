{ lib, ... }: let
  inherit (lib.generators) mkLuaInline;
in {
  imports = [
    ./git
  ];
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
      actions = {
        # Snacks ships toggle_input and toggle_preview but no toggle_list, though
        # Picker:toggle accepts "input"|"list"|"preview".
        toggle_list = mkLuaInline /*lua*/''function(picker)
          return picker:toggle("list")
        end'';
      } // (let
        gen_preview_scroll_line = down: mkLuaInline /*lua*/ ''function(picker)
          local win = picker.preview.win
          if win:valid() then
            vim.api.nvim_win_call(win.win, function()
              vim.cmd("normal! " .. vim.keycode("${if down then "<C-e>" else "<C-y>"}"))
            end)
          end
        end'';
      in {
        # Snacks' preview_scroll_up/down step by the preview's 'scroll' option (half a page).
        # These move a single line, so the Shift+Up/Down keys stay fine-grained and
        # <c-f>/<c-b> keep their half-page step.
        preview_scroll_line_up = gen_preview_scroll_line false;
        preview_scroll_line_down = gen_preview_scroll_line true;
      }) // (let
        # Focus the nearest picker window above (dir = -1) or below (dir = 1) by screen
        # row, since cycle_win walks a fixed list, not screen order. Horizontal layouts
        # have no window above or below, so there it steps through them instead. Window
        # key specs only accept keymap options, so each direction needs its own name.
        gen_focus_vertical = dir: mkLuaInline /*lua*/ ''function(picker)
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
            local dist = (row - cur_row) * ${dir}
            if dist > 0 and (not best_dist or dist < best_dist) then
              best, best_dist = win, dist
            end
          end
          if best then
            vim.api.nvim_set_current_win(best)
          elseif sideways then
            picker:action("cycle_win")
          end
        end'';
      in {
        focus_up = gen_focus_vertical "-1";
        focus_down = gen_focus_vertical "1";
      });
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
  '';
}
