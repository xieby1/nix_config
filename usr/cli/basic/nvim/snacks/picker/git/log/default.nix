{ lib, ... }: {
  nixpkgs.overlays = [(final: prev: {
    vimPlugins = prev.vimPlugins // {
      snacks-nvim = prev.vimPlugins.snacks-nvim.overrideAttrs (old: {
        patches = (old.patches or []) ++ [ ./commit-metadata-and-push-status.patch ];
      });
    };
  })];

  my.nvim.snacks.setupArgs = {
    picker = {
      sources = {
        git_log = {
          # Normal mode as the default mode
          on_show = lib.generators.mkLuaInline ''function() vim.cmd.stopinsert() end'';
          win.input.keys = {
            P = lib.generators.mkLuaInline ''{ "git_push", desc = "Push" }'';
            p = lib.generators.mkLuaInline ''{ "git_pull_ff", desc = "Pull (ff-only)" }'';
          };
        };
      };
    };
  };

  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    do
      local author_width = 6
      local coauthor_width = 4
      local palette = { "String", "Function", "Identifier", "Type", "Statement", "Special" }

      local function author_colors()
        local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
        for i, name in ipairs(palette) do
          local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
          vim.api.nvim_set_hl(0, "SnacksGitLogAuthor" .. i, {
            fg = hl.fg or normal.fg,
            ctermfg = hl.ctermfg or normal.ctermfg,
          })
        end
      end
      author_colors()
      vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("SnacksGitLogAuthors", { clear = true }),
        callback = author_colors,
      })

      local function author_hl(name)
        -- Hash the full text, so truncation and column placement never change its colour.
        local hash = tonumber(vim.fn.sha256(name):sub(1, 8), 16)
        return "SnacksGitLogAuthor" .. (hash % #palette + 1)
      end

      -- Snacks' truncating align counts characters, which can overflow with wide names.
      local function column(text, width)
        if vim.fn.strdisplaywidth(text) > width then
          text = vim.fn.printf("%.*S", width - 1, text) .. "…"
        end
        return vim.fn.printf("%-*S", width, text)
      end

      local function format(item, picker)
        local date = item.date
        if date:sub(1, 10) == os.date("%Y.%m.%d") then
          date = string.rep(" ", 11) .. date:sub(12)
        end
        local coauthors = table.concat(item.coauthors or {}, ", ")
        local ret = {
          { item.commit:sub(1, 8), item.pushed == true and "DiagnosticWarn"
            or item.pushed == false and "DiagnosticError" or "SnacksPickerGitCommit"
          },
          { " " },
          { Snacks.picker.util.align(date, 16), "SnacksPickerGitDate" },
          { " " },
          { column(item.author, author_width), author_hl(item.author) },
          { " " },
          { column(coauthors, coauthor_width), author_hl(coauthors) },
          { item.refs, "GreenSign" },
          { " " },
        }
        Snacks.picker.highlight.extend(ret, require("snacks.picker.format").commit_message(item, picker))
        return ret
      end

      local function focus_main(win)
        if win and vim.api.nvim_win_is_valid(win) then
          vim.api.nvim_set_current_win(win)
        end
      end

      local function target_relpaths(item, main_buf)
        local root = item.cwd and vim.fs.normalize(vim.uv.fs_realpath(item.cwd) or item.cwd)
        if not root then
          return {}
        end
        local prefix = root:gsub("/$", "") .. "/"
        local raw = (item.files and #item.files > 0) and item.files or {}
        if #raw == 0 and main_buf and vim.api.nvim_buf_is_valid(main_buf) then
          local name = vim.api.nvim_buf_get_name(main_buf)
          if name ~= "" then
            raw = { name }
          end
        end
        local targets = {}
        for _, p in ipairs(raw) do
          local norm = vim.fs.normalize(vim.uv.fs_realpath(p) or p)
          if vim.startswith(norm, prefix) then
            norm = norm:sub(#prefix + 1)
          end
          targets[norm] = true
          targets[vim.fn.strtrans(norm)] = true
        end
        return targets
      end

      -- Locate a target file row in gitsigns-diff's 2-space indented tree and open it with focus.
      local function focus_diff_file(targets)
        if next(targets) == nil then
          return
        end
        local panel = vim.api.nvim_get_current_buf()
        if vim.bo[panel].filetype ~= "gitsigns-diff" then
          return
        end
        local lines = vim.api.nvim_buf_get_lines(panel, 2, -1, false)
        local stack = {}
        for i, line in ipairs(lines) do
          if line == "" then
            break
          end
          local spaces, dir = line:match("^(%s*) ([^ ].*)/$")
          if spaces and (#spaces % 2 == 0) then
            local depth = #spaces / 2 + 1
            stack[depth] = dir
            for k = depth + 1, #stack do
              stack[k] = nil
            end
          else
            local fspaces, rest = line:match("^(%s*) %S+ (.*)$")
            if fspaces and (#fspaces % 2 == 0) then
              local depth = #fspaces / 2 + 1
              local name = rest:match(" %-> (.*)$") or rest
              local rel = depth > 1 and (table.concat(stack, "/", 1, depth - 1) .. "/" .. name) or name
              if targets[rel] then
                vim.api.nvim_win_set_cursor(0, { i + 2, 0 })
                local map = vim.fn.maparg("<CR>", "n", false, true)
                if map and map.callback then
                  map.callback()
                end
                return
              end
            end
          end
        end
      end

      local function gitsigns_diff_commit(picker, item)
        if not item or not item.commit then
          return
        end
        local main_win = picker.main
        local main_buf = main_win and vim.api.nvim_win_is_valid(main_win) and vim.api.nvim_win_get_buf(main_win) or nil
        local targets = target_relpaths(item, main_buf)
        picker:close()
        focus_main(main_win)
        require("gitsigns").diff(item.commit, nil, { commit = true, unified = true }, function(err)
          if not err then
            focus_diff_file(targets)
          end
        end)
      end

      local function gitsigns_diffthis(picker, item)
        if not item or not item.commit then
          return
        end
        local main_win = picker.main
        picker:close()
        focus_main(main_win)
        if not vim.b.gitsigns_status_dict then
          Snacks.notify.warn("Current buffer is not attached to gitsigns")
          return
        end
        -- Close any existing unified view first; otherwise diffthis toggles off instead of switching.
        local unified = require("gitsigns.unified")
        if unified.get_view() then
          unified.close(vim.api.nvim_get_current_win())
        end
        require("gitsigns").diffthis(item.commit, { unified = true })
      end

      for _, source in ipairs({ "git_log", "git_log_file", "git_log_line" }) do
        local opts = Snacks.config.picker.sources[source] or {}
        opts.format = format
        opts.on_show = function() vim.cmd.stopinsert() end
        opts.confirm = "gitsigns_diff_commit"
        opts.actions = vim.tbl_extend("force", opts.actions or {}, {
          gitsigns_diff_commit = gitsigns_diff_commit,
          gitsigns_diffthis = gitsigns_diffthis,
        })
        opts.win = vim.tbl_deep_extend("force", opts.win or {}, {
          input = {
            keys = {
              D = { "gitsigns_diffthis", desc = "Diff current file vs commit" },
            },
          },
          list = {
            keys = {
              D = { "gitsigns_diffthis", desc = "Diff current file vs commit" },
            },
          },
        })
        Snacks.config.picker.sources[source] = opts
      end

      vim.keymap.set('n', '<space>l', function() Snacks.picker.git_log() end)
      vim.keymap.set('n', '<space>L', function() Snacks.picker.git_log_file() end)
    end
  '';
}
