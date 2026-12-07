# Comparisons:
# - neoscroll.nvim: only support few scroll motion, does not support gg, G, S-up, S-down,
#                   see: https://github.com/karb94/neoscroll.nvim/issues/23
{ lib, ... }: {
  config.my.nvim.snacks.extraLuaConfig = /*lua*/''
    -- Ctrl-U/Ctrl-D scroll half a page and move the cursor by the same number of
    -- buffer lines, generally preserving its screen row. These expression mappings
    -- instead emit count * 'scroll' Ctrl-Y/Ctrl-E keys, which scroll the viewport
    -- while preserving the cursor's text line until it must move to stay visible.
    vim.keymap.set('n', '<S-Up>', function()
      return (vim.v.count1 * vim.wo.scroll) .. '<C-y>'
    end, { expr = true })
    vim.keymap.set('n', '<S-Down>', function()
      return (vim.v.count1 * vim.wo.scroll) .. '<C-e>'
    end, { expr = true })
  '';

  config.my.nvim.snacks.setupArgs = {
    scroll = lib.generators.mkLuaInline /*lua*/''{
      enabled = true,
      filter = function(buf)
        -- default filter does not allow in terminal, remove this limit!
        -- return vim.g.snacks_scroll ~= false and vim.b[buf].snacks_scroll ~= false and vim.bo[buf].buftype ~= "terminal"
        return vim.g.snacks_scroll ~= false and vim.b[buf].snacks_scroll ~= false
      end,
    }'';
  };
}
