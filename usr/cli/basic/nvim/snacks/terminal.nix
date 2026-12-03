{ ... }: {
  my.nvim.snacks.setupArgs = {
    styles = {
      terminal = {
        # Match normal buffers: SnacksNormal/SnacksNormalNC link to NormalFloat,
        # whose background may differ from Normal. Preserve Snacks' other highlights.
        wo.winhighlight = "Normal:Normal,NormalNC:Normal,WinBar:SnacksWinBar,WinBarNC:SnacksWinBarNC,FloatTitle:SnacksTitle,FloatFooter:SnacksFooter,WinSeparator:SnacksWinSeparator";
      };
      terminal_top = {
        position = "top";
        # relative to the current window, not the whole editor
        relative = "win";
        height = 0.3;
        border = "bottom";
        stack = false;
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
      Snacks.terminal(nil, {
        win = { style = "terminal_top" },
      })
    end, { desc = "Terminal above current window" })

    vim.keymap.set("n", "<leader>tf", function()
      Snacks.terminal(nil, {
        win = { style = "terminal_float" },
      })
    end, { desc = "Floating terminal" })
  '';
}
