{ lib, ... }: {
  config.my.nvim.blink-cmp.setupArgs = {
    sources = {
      default = ["cwd_path"];
      providers = {
        cwd_path = {
          name = "CwdPath";
          module = "blink.cmp.sources.path";
          # Same priority as the default path source.
          score_offset = 3;
          enabled = lib.generators.mkLuaInline /*lua*/ ''function()
            local buf_dir = vim.fn.expand(('#%d:p:h'):format(vim.api.nvim_get_current_buf()))
            -- Condition 1: Same dir → Path source already covers it.
            if vim.fn.resolve(buf_dir) == vim.fn.resolve(vim.fn.getcwd()) then
              return false
            end
            -- Condition 2: Absolute path (~/ or /) → doesn't depend on cwd.
            do
              local col = vim.api.nvim_win_get_cursor(0)[2]
              local line = vim.api.nvim_get_current_line()
              local prefix = line:sub(1, col):match("[^%s'\"`{}%[%]()<>,;:]*$") or ""
              if prefix:match("^[~/]") ~= nil then
                return false
              end
            end
            return true
          end'';
          opts.get_cwd = lib.generators.mkLuaInline "function(_) return vim.fn.getcwd() end";
        };
      };
    };
  };
}
