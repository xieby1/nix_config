{ pkgs, lib, config, ... }: {
  options = {
    my.nvim.which-key.setupArgs = lib.mkOption {
      default = {};
      type = lib.types.attrsOf lib.types.anything;
    };
    my.nvim.which-key.extraLuaConfig = lib.mkOption {
      default = "";
      type = lib.types.lines;
    };
  };
  config.programs.neovim = {
    plugins = [{
      plugin = pkgs.vimPlugins.which-key-nvim;
      type = "lua";
      config = /*lua*/ ''
        require("which-key").setup(${lib.generators.toLua {} config.my.nvim.which-key.setupArgs})
      '' + config.my.nvim.which-key.extraLuaConfig;
    }];
  };
  config.my.nvim.which-key.setupArgs = {
    # disable default auto triggers
    triggers = [];
  };
}
