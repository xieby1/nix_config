{ ... }: {
  nixpkgs.overlays = [(final: prev: {
    vimPlugins = prev.vimPlugins // {
      snacks-nvim = prev.vimPlugins.snacks-nvim.overrideAttrs (old: {
        patches = (old.patches or []) ++ [ ./close-on-nonzero-exit.patch ];
      });
    };
  })];

  my.nvim.snacks.setupArgs = {
    styles = {
      terminal = {
        # Ordinary terminal windows match ordinary buffers.
        wo.winhighlight = "Normal:Normal,NormalNC:Normal";
      };
      terminal_current = {
        position = "current";
        wo.winbar = "";
      };
      terminal_float = {
        position = "float";
        width = 0; # full
        height = 0; # full
        border = "rounded";
        # Match Sonokai's native Snacks picker appearance.
        wo.winhighlight = "Normal:SnacksPicker,NormalNC:SnacksPicker,FloatBorder:SnacksPickerBorder,FloatTitle:SnacksPickerTitle,FloatFooter:SnacksPickerFooter";
      };
    };
  };
  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    local function current_file_dir()
      if vim.bo.buftype == "terminal" then
        return nil
      end
      local file = vim.api.nvim_buf_get_name(0)
      return file ~= "" and vim.fs.dirname(file) or nil
    end

    -- Snacks keys terminal instances by cwd and count, not by window style.
    vim.keymap.set({"n", 'v', 'i', 't'}, "<A-t>", function()
      local cwd = current_file_dir() or vim.fn.getcwd()
      vim.cmd("horizontal new")
      Snacks.terminal.open(nil, { count = 1, cwd = cwd, win = { style = "terminal_current" } })
    end, { desc = "Terminal above current window (buffer directory)" })

    vim.keymap.set({"n", 'v', 'i', 't'}, "<A-T>", function()
      local cwd = vim.fn.getcwd()
      vim.cmd("horizontal new")
      Snacks.terminal.open(nil, { count = 1, cwd = cwd, win = { style = "terminal_current" } })
    end, { desc = "Terminal above current window (cwd)" })

    -- Snacks.terminal keys by cwd, which varies with the current buffer; keep one
    -- float per mapping so pressing the key toggles hide/show instead of respawning.
    local function float_toggle(cwd_fn)
      local term
      return function()
        if term and term:buf_valid() then
          term:toggle()
        else
          term = Snacks.terminal.open(nil, { count = 2, cwd = cwd_fn(), win = { style = "terminal_float" } })
        end
      end
    end

    vim.keymap.set({"n", 'v', 'i', 't'}, "<A-f>", float_toggle(function()
      return current_file_dir() or vim.fn.getcwd()
    end), { desc = "Toggle floating terminal (buffer directory)" })

    vim.keymap.set({"n", 'v', 'i', 't'}, "<A-F>", float_toggle(vim.fn.getcwd), { desc = "Toggle floating terminal (cwd)" })
  '';
}
