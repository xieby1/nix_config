{ pkgs, lib, config, ... }: {
  imports = [
    ./image
    ./picker
    ./scroll.nix
    ./terminal.nix
    ./lazygit.nix
  ];
  options = {
    my.nvim.snacks.setupArgs = lib.mkOption {
      default = {};
      type = (pkgs.formats.lua {}).type;
    };
    my.nvim.snacks.extraLuaConfig = lib.mkOption {
      default = "";
      type = lib.types.lines;
    };
  };
  config.programs.neovim = {
    plugins = [{
      plugin = pkgs.vimPlugins.snacks-nvim;
      type = "lua";
      config = /*lua*/ ''
        require("snacks").setup(${lib.generators.toLua {} config.my.nvim.snacks.setupArgs})
      '' + config.my.nvim.snacks.extraLuaConfig;
    }];
  };
}
