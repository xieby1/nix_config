#MC # mini-nvim: a nvim distro
#MC
#MC mini-nvim is wonderful nvim plugin!
#MC I found it due to below link:
#MC indent-blankline.nvim is too complex.
#MC However, it does not support basic functionality like highlight current indentation
#MC See: https://github.com/lukas-reineke/indent-blankline.nvim/issues/649
{ pkgs, lib, ... }: {
  programs.neovim = {
    plugins = [{
      plugin = pkgs.vimPlugins.mini-nvim;
      type = "lua";
      config = ''
        require('mini.indentscope').setup{
          options = {
            try_as_border = true,
          },
        }

        -- mini.animate looks promising, and can totally replace vim-smoothie
        -- However, bugs seem exist:
        -- * touchpad scroll become slow
        -- * background color blinks when create window
        -- * background color broken after q::q
        -- require('mini.animate').setup()

        require('mini.icons').setup()

        require('mini.surround').setup({
          mappings = {
            add = '<a-s>a',
            delete = '<a-s>d',
            find = '<a-s>f',
            find_left = '<a-s>F',
            highlight = '<a-s>h',
            replace = '<a-s>r',
          },
        })
      '';
    }];
  };
  my.nvim.which-key.setupArgs = {
    triggers = [
      (lib.generators.mkLuaInline /*lua*/''{"<a-s>", mode = {"n", "v", "i"}}'')
    ];
  };
}
