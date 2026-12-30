{ lib, ... }: {
  programs.neovim.initLua = /*lua*/ ''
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
  my.nvim.which-key.setupArgs = {
    triggers = [
      (lib.generators.mkLuaInline /*lua*/''{"<a-s>", mode = {"n", "v", "i"}}'')
    ];
  };
}
