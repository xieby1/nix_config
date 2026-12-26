{ ... }: {
  programs.neovim.initLua = /*lua*/''
    local function definition_root()
      local clients = vim.lsp.get_clients({ bufnr = 0 })
      for _, client in ipairs(clients) do
        if client.root_dir then
          return client.root_dir
        end
      end
      return vim.fs.root(0, { ".git" }) or vim.fn.getcwd()
    end

    -- TODO: replace text grep with Tree-sitter or ast-grep to exclude comments.
    local function grep_definition()
      Snacks.picker.grep_word({
        search = vim.fn.expand("<cword>"),
        cwd = definition_root(),
        exclude = { "*.md", "*.markdown", "*.rst", "*.typ" },
      })
    end

    local function ctags_definition(on_empty)
      local bufnr = vim.api.nvim_get_current_buf()
      -- LSP tagfunc can mask the tags file with a declaration-only result.
      local tagfunc = vim.bo[bufnr].tagfunc
      vim.bo[bufnr].tagfunc = ""
      Snacks.picker.tags({
        search = vim.fn.expand("<cword>"),
        auto_confirm = true,
        jump = { tagstack = true },
        on_close = function(picker)
          if vim.api.nvim_buf_is_valid(bufnr) then
            vim.bo[bufnr].tagfunc = tagfunc
          end
          if on_empty and picker:empty() then
            vim.schedule(on_empty)
          end
        end,
      })
    end

    vim.keymap.set("n", "g]", ctags_definition)

    vim.keymap.set("n", "gd", function()
      local clients = vim.lsp.get_clients({
        bufnr = 0,
        method = "textDocument/definition",
      })

      if #clients == 0 then
        return ctags_definition(grep_definition)
      end

      Snacks.picker.lsp_definitions({
        on_close = function(picker)
          if picker:empty() then
            vim.schedule(function()
              ctags_definition(grep_definition)
            end)
          end
        end,
      })
    end)
  '';
}
