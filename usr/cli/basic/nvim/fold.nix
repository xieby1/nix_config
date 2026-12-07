#MC # fold
{ ... }: {
  programs.neovim = {
    initLua = /*lua*/''
      function _G.MyFoldText()
        local first, last = vim.v.foldstart, vim.v.foldend
        local width = vim.bo.shiftwidth
        local padding = 0
        if vim.bo.expandtab then
          padding = math.floor(vim.v.foldlevel / (width + 1)) - 1
        elseif width > 0 then
          local indent = vim.fn.indent(first)
          padding = indent - math.floor(indent / width)
        end
        return string.rep(' ', padding) .. vim.fn.getline(first) .. ' …… '
          .. vim.fn.trim(vim.fn.getline(last)) .. string.rep(' ', 200)
      end
      vim.o.foldmethod = 'indent'
      vim.o.foldlevel = 20
      vim.o.foldtext = 'v:lua.MyFoldText()'

      function _G.FoldNumberColumn()
        if not vim.wo.number and not vim.wo.relativenumber then return "" end
        local line = vim.v.lnum
        if vim.wo.signcolumn == 'number' and vim.v.virtnum == 0 and vim.fn.foldclosed(line) == line then
          -- Keep Neovim's native sign when it occupies the number slot.
          local row = line - 1
          local signs = vim.api.nvim_buf_get_extmarks(0, -1, { row, 0 }, { row, -1 }, { type = 'sign', details = true })
          for _, mark in ipairs(signs) do
            if mark[4].sign_text then return '%l ' end
          end
          return '… '
        end
        return '%l '
      end
      vim.o.statuscolumn = '%C%s%=%{%v:lua.FoldNumberColumn()%}'

      local function jump_closed_fold(step)
        local line = vim.fn.line('.')
        local last = vim.fn.line('$')
        local boundary = step > 0 and vim.fn.foldclosedend or vim.fn.foldclosed
        for _ = 1, vim.v.count1 do
          local edge = boundary(line)
          line = (edge == -1 and line or edge) + step
          while line >= 1 and line <= last and vim.fn.foldclosed(line) == -1 do
            line = line + step
          end
          if line < 1 or line > last then return end
          line = vim.fn.foldclosed(line)
          vim.api.nvim_win_set_cursor(0, { line, 0 })
        end
      end
      vim.keymap.set('n', '[z', function() jump_closed_fold(-1) end, { desc = 'Previous closed fold' })
      vim.keymap.set('n', ']z', function() jump_closed_fold(1) end, { desc = 'Next closed fold' })

      -- Decrease foldcolumn
      vim.keymap.set('n', 'z-', function()
        local value = tonumber(vim.o.foldcolumn) or 0
        if value > 0 then
          vim.o.foldcolumn = tostring(value - 1)
        end
      end, { desc = 'Decrease foldcolumn' })
      -- Increase foldcolumn
      vim.keymap.set('n', 'z=', function()
        local value = tonumber(vim.o.foldcolumn) or 0
        vim.o.foldcolumn = tostring(value + 1)
      end, { desc = 'Increase foldcolumn' })
    '';
  };
}
