#MC # git-wip: auto wip branch
{ pkgs, ... }:
let
  src = (import <npins> { input = ./sources.json; }).git-wip;
  git-wip = pkgs.callPackage (src + "/nix/package.nix") {
    inherit pkgs;
    version = "0.4-b1b9501";
  };
  git-wip-plugin = pkgs.vimUtils.buildVimPlugin {
    name = "git-wip";
    inherit src;
  };
in {
  cachix_packages = [ git-wip ];

  home.packages = [ git-wip ];

  programs.neovim.plugins = [{
    plugin = git-wip-plugin;
    type = "lua";
    config = /*lua*/''
      require("git-wip").setup({
        untracked = true,
      })
    '';
  }];
}
