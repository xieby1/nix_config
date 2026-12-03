{ ... }: {
  my.nvim.snacks.setupArgs = {
    styles = {
      terminal = {
        # Match normal buffers: SnacksNormal/SnacksNormalNC link to NormalFloat,
        # whose background may differ from Normal. Preserve Snacks' other highlights.
        wo.winhighlight = "Normal:Normal,NormalNC:Normal,WinBar:SnacksWinBar,WinBarNC:SnacksWinBarNC,FloatTitle:SnacksTitle,FloatFooter:SnacksFooter,WinSeparator:SnacksWinSeparator";
      };
      terminal_current = {
        position = "current";
      };
      terminal_float = {
        position = "float";
        width = 0; # full
        height = 0; # full
        border = "rounded";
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
