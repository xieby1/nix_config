{ pkgs, lib, ... }: {
  config.programs.neovim.plugins = [
    pkgs.vimPlugins.blink-cmp-dictionary
  ];
  config.my.nvim.blink-cmp.setupArgs = {
    sources = {
      # A large order makes dictionary last source
      default = lib.mkOrder (1000 * 1000) [ "dictionary" ];
      providers = {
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
            dictionary_directories = [(lib.generators.mkLuaInline "vim.fn.expand('~/Gist/dicts/blink-cmp')")];
          };
        };
      };
    };
  };
}
