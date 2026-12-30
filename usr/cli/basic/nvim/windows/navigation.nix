{ ... }: { programs.neovim.initLua = /*lua*/ ''
  -- Don't equalize other windows when splitting or closing one.
  vim.opt.equalalways = false
  vim.keymap.set('n', '<C-w><C-Left>', '<C-w><Left>')
  vim.keymap.set('n', '<C-w><C-Right>', '<C-w><Right>')
  vim.keymap.set('n', '<C-w><C-Up>', '<C-w><Up>')
  vim.keymap.set('n', '<C-w><C-Down>', '<C-w><Down>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-Left>', '<Cmd>wincmd h<CR>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-Right>', '<Cmd>wincmd l<CR>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-Up>', '<Cmd>wincmd k<CR>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-Down>', '<Cmd>wincmd j<CR>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-Left>', '<Cmd>aboveleft vsplit<CR>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-Right>', '<Cmd>belowright vsplit<CR>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-Up>', '<Cmd>aboveleft split<CR>')
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-Down>', '<Cmd>belowright split<CR>')
''; }
