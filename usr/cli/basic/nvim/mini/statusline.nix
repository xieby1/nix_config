{ ... }: {
  programs.neovim.initLua = /*lua*/ ''
    local mini_statusline = function()
      return (MiniStatusline.combine_groups({
        { strings = {
          MiniStatusline.section_filename({ trunc_width = 70 }),
          MiniStatusline.section_git({}),
          MiniStatusline.section_diff({}),
          ( function()
            if not vim.diagnostic.is_enabled({ bufnr = 0 }) then return "" end

            local counts = vim.diagnostic.count(0)
            local severity = vim.diagnostic.severity
            local sections = {}
            for _, item in ipairs({
              { severity.ERROR, '%#DiagnosticError#%#StatusLine#' },
              { severity.WARN, '%#DiagnosticWarn#%#StatusLine#' },
            }) do
              local count = counts[item[1]] or 0
              if count > 0 then table.insert(sections, item[2] .. count) end
            end
            return #sections > 0 and table.concat(sections) or ""
          end )(),
        } },
        '%<', -- Mark general truncate point
        '%=', -- End left alignment
        "%-8.(%l,%v%) %P",
      -- combine_groups() adds leading padding; remove it without changing section spacing.
      })):sub(2)
    end
    require('mini.statusline').setup({
      content = {
        active = mini_statusline,
        inactive = mini_statusline,
      }
    })
  '';
}
