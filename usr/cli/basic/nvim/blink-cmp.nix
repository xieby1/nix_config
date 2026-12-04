#MC # completion
#MC # blink-cmp vs nvim-cmp
#MC # * as the config looks too hacking and too many issues remaining unsolved in github
#MC # * and nvim-cmp last maintain is 5 months ago, blink-cmp is 5 days ago.
#MC # * and minuet-ai-nvim delay in nvim-cmp and not solved, blink-cmp is async
# TODO: split providers into separate files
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
  config.programs.neovim.plugins = [
  pkgs.vimPlugins.blink-cmp-dictionary
  {
    # match unicode characters => match alphabet characters instead.
    # E.g. I don't want to completion a long CJK sentence.
    # E.g. I want alphabet next to CJK can be completed: "例子example"
    #      In original blink-fuzzy-lib, "example" cannot be completed.
    # (Due to the libblink_cmp_fuzzy being not easy to be patched,
    # the nix patch code becomes a large chunk as below.)
    plugin = pkgs.vimPlugins.blink-cmp.overrideAttrs (old: let
      postPatch = ''
        ## This is where texts being collected
        sed -i 's/\\p{L}/a-zA-Z/g' lua/blink/cmp/fuzzy/rust/lib.rs
        ## This is where trigger range is decided
        ## This change will break blink-fuzzy-lib check, so doCheck=false
        sed -i 's/\\p{L}/a-zA-Z/g' lua/blink/cmp/fuzzy/rust/keyword.rs
      '';
    in {
      # Here, postPatch does not effect blink-fuzzy-lib,
      # however, for consistency between source code and libblink_cmp_fuzzy.so,
      # I patch the source code as well.
      inherit postPatch;

      preInstall = let
        ext = pkgs.stdenv.hostPlatform.extensions.sharedLibrary;
        blink-fuzzy-lib = old.passthru.blink-fuzzy-lib.overrideAttrs { inherit postPatch; doCheck=false; };
      in ''
        mkdir -p target/release
        ln -s ${blink-fuzzy-lib}/lib/libblink_cmp_fuzzy${ext} target/release/libblink_cmp_fuzzy${ext}
      '';
    });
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
      "<A-9>" = acceptIndex 9;
      "<A-0>" = acceptIndex 10;
      "<A-a>" = mkLuaInline "require('minuet').make_blink_map()";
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
      default = ["lsp" "path" "cwd_path" "buffer" "snippets" "minuet" "dictionary"];
      providers = {
        # The default { 'buffer' } only shows buffer completions when LSP returns no items.
        # Clear the fallback list so buffer completions always participate.
        lsp.fallbacks = [];
        cwd_path = {
          name = "CwdPath";
          module = "blink.cmp.sources.path";
          # Same priority as the default path source.
          score_offset = 3;
          enabled = mkLuaInline /*lua*/ ''function()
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
          opts.get_cwd = mkLuaInline "function(_) return vim.fn.getcwd() end";
        };
        # Copied from blink's default get_bufnrs. Keep all visible buffers (e.g. help)
        # by omitting the nofile filter below.
        buffer.opts.get_bufnrs = mkLuaInline /*lua*/ ''function()
          return vim.iter(vim.api.nvim_list_wins())
            :map(function(win) return vim.api.nvim_win_get_buf(win) end)
            -- :filter(function(buf) return vim.bo[buf].buftype ~= 'nofile' end)
            :totable()
        end'';
        minuet = {
          name = "minuet";
          module = "minuet.blink";
          async = true;
          # Should match minuet.config.request_timeout (seconds) * 1000.
          timeout_ms = 3000;
          score_offset = -1;
        };
        # Unlike blink-cmp-dat-word, blink-cmp-dictionary handles capitalization.
        dictionary = {
          name = "dict";
          module = "blink-cmp-dictionary";
          min_keyword_length = 3;
          score_offset = -4; # Lower priority than buffer's -3.
          opts = {
            # TODO: remove words shorter than 3 characters.
            dictionary_files = [ "${pkgs.fetchurl {
              url = "https://github.com/dwyl/english-words/raw/8179fe68775df3f553ef19520db065228e65d1d3/words_alpha.txt";
              sha256 = "sha256-PtDJRhDYvPfBG7tJxWqknHI00ytmgk35H1VBaeVy2kg=";
            }}" ];
            dictionary_directories = [(mkLuaInline "vim.fn.expand('~/Gist/dicts/blink-cmp')")];
          };
        };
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
