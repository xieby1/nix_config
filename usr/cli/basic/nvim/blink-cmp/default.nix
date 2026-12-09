#MC # completion
#MC # blink-cmp vs nvim-cmp
#MC # * as the config looks too hacking and too many issues remaining unsolved in github
#MC # * and nvim-cmp last maintain is 5 months ago, blink-cmp is 5 days ago.
#MC # * and minuet-ai-nvim delay in nvim-cmp and not solved, blink-cmp is async
{ pkgs, lib, config, ... }: {
  # TODO: abstract my.nvim.*.setupArgs,extraLuaConfig to a standard nvim module
  options = {
    my.nvim.blink-cmp.setupArgs = lib.mkOption {
      default = {};
      type = (pkgs.formats.lua {}).type;
    };
    my.nvim.blink-cmp.extraLuaConfig = lib.mkOption {
      default = "";
      type = lib.types.lines;
    };
  };
  imports = [
    ./match-alphabet-only.nix
    ./dictionary.nix
    ./cwd_path.nix
  ];
  config.programs.neovim.plugins = [{
    plugin = pkgs.vimPlugins.blink-cmp;
    type = "lua";
    config = /*lua*/ ''
      require("blink.cmp").setup(${lib.generators.toLua {} config.my.nvim.blink-cmp.setupArgs})
    '' + config.my.nvim.blink-cmp.extraLuaConfig;
  }];
  config.my.nvim.blink-cmp.setupArgs = let
    inherit (lib.generators) mkLuaInline;
    acceptIndex = i: [ (mkLuaInline "function(cmp) cmp.accept({ index = ${toString i} }) end") ];
  in {
    keymap = {
      preset = "none";
      "<Tab>"   = ["select_next" "fallback"];
      "<S-Tab>" = ["select_prev" "fallback"];
      "<Up>"   = [(mkLuaInline "function(cmp) return cmp.select_prev({ auto_insert = false }) end") "fallback"];
      "<Down>" = [(mkLuaInline "function(cmp) return cmp.select_next({ auto_insert = false }) end") "fallback"];
      "<CR>" = ["accept" "fallback"];
      "<A-1>" = acceptIndex 1;
      "<A-2>" = acceptIndex 2;
      "<A-3>" = acceptIndex 3;
      "<A-4>" = acceptIndex 4;
      "<A-5>" = acceptIndex 5;
      "<A-6>" = acceptIndex 6;
      "<A-7>" = acceptIndex 7;
      "<A-8>" = acceptIndex 8;
      # <A-9>/<A-0> are window width resize keys (see ../windows/resize.nix);
      # blink's buffer-local insert maps would shadow them.
      # "<A-9>" = acceptIndex 9;
      # "<A-0>" = acceptIndex 10;
    };
    completion = {
      documentation.auto_show = true;
      menu.draw = {
        columns = [
          ["item_idx"]
          ["kind_icon"]
          (mkLuaInline ''{ "label", "label_description", gap = 1 }'')
          ["source_name"]
        ];
        components.item_idx = {
          text = mkLuaInline "function(ctx) return ctx.idx == 10 and '0' or ctx.idx >= 10 and ' ' or tostring(ctx.idx) end";
          highlight = "BlinkCmpSource"; # Optional: only changes the item number's color.
        };
      };
      list.selection.preselect = false;
    };
    sources = {
      default = ["lsp" "path" "buffer" "snippets"];
      providers = {
        # The default { 'buffer' } only shows buffer completions when LSP returns no items.
        # Clear the fallback list so buffer completions always participate.
        lsp.fallbacks = [];
        # Copied from blink's default get_bufnrs. Keep all visible buffers (e.g. help)
        # by omitting the nofile filter below.
        buffer.opts.get_bufnrs = mkLuaInline /*lua*/ ''function()
          return vim.iter(vim.api.nvim_list_wins())
            :map(function(win) return vim.api.nvim_win_get_buf(win) end)
            -- :filter(function(buf) return vim.bo[buf].buftype ~= 'nofile' end)
            :totable()
        end'';
      };
    };
    cmdline = {
      # TODO: Re-enable when blink can complete a single quote in the cmdline,
      # e.g. `:h statusline` → `:h 'statusline'`.
      enabled = false;
      keymap = {
        preset = "inherit";
        "<Tab>" = ["show_and_insert" "select_next"];
        "<CR>" = ["accept_and_enter" "fallback"];
      };
      completion.list.selection.preselect = false;
    };
  };
  config.my.nvim.blink-cmp.extraLuaConfig = /*lua*/ ''
    vim.lsp.config('*', {
      capabilities = require('blink.cmp').get_lsp_capabilities(),
    })
  '';
}
