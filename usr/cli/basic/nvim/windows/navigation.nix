{ ... }: { programs.neovim.initLua = /*lua*/ ''
  -- Don't equalize other windows when splitting or closing one.
  vim.opt.equalalways = false
  vim.keymap.set('n', '<C-w><C-Left>', '<C-w><Left>')
  vim.keymap.set('n', '<C-w><C-Right>', '<C-w><Right>')
  vim.keymap.set('n', '<C-w><C-Up>', '<C-w><Up>')
  vim.keymap.set('n', '<C-w><C-Down>', '<C-w><Down>')
  vim.keymap.set('n', '<A-Left>', '<C-w><Left>')
  vim.keymap.set('n', '<A-Right>', '<C-w><Right>')
  vim.keymap.set('n', '<A-Up>', '<C-w><Up>')
  vim.keymap.set('n', '<A-Down>', '<C-w><Down>')
  vim.keymap.set('n', '<A-S-Left>', '<Cmd>aboveleft vsplit<CR>')
  vim.keymap.set('n', '<A-S-Right>', '<Cmd>belowright vsplit<CR>')
  vim.keymap.set('n', '<A-S-Up>', '<Cmd>aboveleft split<CR>')
  vim.keymap.set('n', '<A-S-Down>', '<Cmd>belowright split<CR>')
''; }
