{ ... }: {
  nixpkgs.overlays = [(final: prev: {
    vimPlugins = prev.vimPlugins // {
      snacks-nvim = prev.vimPlugins.snacks-nvim.overrideAttrs (old: {
        patches = (old.patches or []) ++ [ ./main.patch ];
      });
    };
  })];

  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    do
      local author_width = 6
      local coauthor_width = 4

      -- Snacks' truncating align counts characters, which can overflow with wide names.
      local function column(text, width)
        if width <= 0 then return "" end
        if vim.fn.strdisplaywidth(text) > width then
          local length = vim.fn.strchars(text)
          repeat
            length = length - 1
            text = vim.fn.strcharpart(text, 0, length)
          until vim.fn.strdisplaywidth(text) < width
          text = text .. "…"
        end
        return text .. string.rep(" ", width - vim.fn.strdisplaywidth(text))
      end

      local function format(item, picker)
        local ret = {
          { picker.opts.icons.git.commit, "SnacksPickerGitCommit" },
          { column(item.commit, 8), "SnacksPickerGitCommit" },
          { " " },
          { Snacks.picker.util.align(item.date, 16), "SnacksPickerGitDate" },
          { " " },
          { column(item.author, author_width), "SnacksPickerGitAuthor" },
          { " " },
          { column(table.concat(item.coauthors or {}, ", "), coauthor_width), "SnacksPickerGitAuthor" },
          { " " },
        }
        Snacks.picker.highlight.extend(ret, require("snacks.picker.format").commit_message(item, picker))
        return ret
      end

      for _, source in ipairs({ "git_log", "git_log_file", "git_log_line" }) do
        local opts = Snacks.config.picker.sources[source] or {}
        opts.format = format
        Snacks.config.picker.sources[source] = opts
      end
    end
  '';
}
