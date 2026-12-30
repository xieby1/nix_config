{ iconCatalogs, ... }: {
  my.nvim.snacks.setupArgs.picker.sources.icons.custom_sources.latex =
    iconCatalogs.julia-latex-symbols-json;
  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    do
      -- Keep the built-in parsers: custom_sources expects a different JSON format.
      local sources = require("snacks.picker.source.icons").sources
      sources.nerd_fonts.url = "${iconCatalogs.nerd-fonts-glyphs}"
      sources.emoji.url = "${iconCatalogs.unicode-emoji}"

      vim.keymap.set({'n', 'i'}, '<a-i>', function()
        local from_insert = vim.fn.mode():sub(1, 1) == 'i'
        local win, buf = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
        local pos = vim.api.nvim_win_get_cursor(0)
        Snacks.picker.icons({
          layout = { preset = "select" },
          transform = function(item)
            item.text = item.icon .. " " .. item.text
          end,
          -- The default confirm ("put", Snacks.picker.actions.paste) pastes in normal mode and
          -- schedules `startinsert!` to re-enter insert mode. `startinsert!` moves the cursor to
          -- end of line, and its scheduled call races with prompt teardown (can stay in normal mode).
          -- Insert from insert mode at the saved insert cursor instead, right of the glyph.
          confirm = function(picker, item, action)
            local value = item and (item[action.field] or item.data or item.text) or ""
            picker:close()
            if not from_insert then
              if value ~= "" then vim.api.nvim_paste(value, true, -1) end
              return
            end
            -- Defer past the picker's scheduled prompt/window teardown before starting insert.
            vim.defer_fn(function()
              if not (vim.api.nvim_win_is_valid(win) and vim.api.nvim_buf_is_valid(buf)) then return end
              vim.api.nvim_set_current_win(win)
              vim.api.nvim_buf_set_text(buf, pos[1] - 1, pos[2], pos[1] - 1, pos[2], { value })
              vim.cmd.startinsert()
              vim.api.nvim_win_set_cursor(win, { pos[1], pos[2] + #value })
            end, 20)
          end,
        })
      end)
    end
  '';
}
