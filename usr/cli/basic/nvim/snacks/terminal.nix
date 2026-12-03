{ ... }: {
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
    vim.keymap.set("n", "<leader>tt", function()
      vim.cmd('horizontal new')
      Snacks.terminal(nil, {
        win = { style = "terminal_current" },
      })
    end, { desc = "Terminal above current window" })

    vim.keymap.set("n", "<leader>tf", function()
      Snacks.terminal(nil, {
        win = { style = "terminal_float" },
      })
    end, { desc = "Floating terminal" })
  '';
}
