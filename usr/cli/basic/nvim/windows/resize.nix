{ ... }: { programs.neovim.initLua = /*lua*/ ''
  -- <Cmd> instead of <C-w>, which deletes the previous word in insert mode.
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-->', '<Cmd>wincmd -<CR>', { desc = 'Shrink height by one row' })
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-=>', '<Cmd>wincmd +<CR>', { desc = 'Grow height by one row' })
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-9>', '<Cmd>wincmd <<CR>', { desc = 'Shrink width by one column' })
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-0>', '<Cmd>wincmd ><CR>', { desc = 'Grow width by one column' })
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-->', '<Cmd>wincmd _<CR>', { desc = 'Maximize height' })
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-9>', '<Cmd>wincmd |<CR>', { desc = 'Maximize width' })

  local function equalize(back, forward, size, move_border)
    local origin = vim.api.nvim_get_current_win()
    if vim.api.nvim_win_get_config(origin).relative ~= "" then return end
    local stack = { origin }
    for _, dir in ipairs({ back, forward }) do
      local win = origin
      while true do
        -- Ask where Ctrl-W would go from each window, without changing focus.
        local next_win = vim.api.nvim_win_call(win, function()
          return vim.fn.win_getid(vim.fn.winnr(dir))
        end)
        if next_win == win then break end
        table.insert(stack, dir == back and 1 or #stack + 1, next_win)
        win = next_win
      end
    end
    local total = 0
    for _, win in ipairs(stack) do total = total + size(win) end
    local base, extra = math.floor(total / #stack), total % #stack
    -- An inner divider may need another pass after an outer divider frees space.
    for _ = 1, #stack - 1 do
      local equal = true
      for i = 1, #stack - 1 do
        local target = base + (i <= extra and 1 or 0)
        local delta = target - size(stack[i])
        if delta ~= 0 then
          move_border(stack[i], delta)
          equal = false
        end
      end
      if equal then break end
    end
  end

  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-=>', function()
    equalize('k', 'j', vim.api.nvim_win_get_height, vim.fn.win_move_statusline)
  end, { desc = 'Equalize heights in this column' })
  vim.keymap.set({'n', 'v', 'i', 't'}, '<A-S-0>', function()
    equalize('h', 'l', vim.api.nvim_win_get_width, vim.fn.win_move_separator)
  end, { desc = 'Equalize widths in this row' })
''; }
