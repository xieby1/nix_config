{ enableExtendedCLI }:
{ config, lib, ... }:
let
  npinsed = import <npins> {input=./sources.json;};
  # Pi updates independently of the main Nixpkgs pin.
  pipkgs = import npinsed.nixpkgs {};
in {
  imports = [
    ./footer-session-size
    ./tree-prune
    ./fullscreen-scrollable-widgets
    ./fullscreen-focus-propagation

    (lib.modules.importApply ./extensions {
      inherit enableExtendedCLI pipkgs;
      sources = npinsed;
    })
    ./providers
  ] ++ lib.optionals enableExtendedCLI [
    (lib.modules.importApply ./pi-web {src = npinsed.pi-web;})
  ];

  options.my.pi = {
    overrides = lib.mkOption {
      type = lib.types.listOf (lib.types.functionTo lib.types.package);
      default = [];
      description = "Package transformations applied left to right to the pinned Pi CLI.";
    };
    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "Pi CLI after applying my.pi.overrides.";
    };
  };
  config.my.pi.finalPackage = lib.foldl' (pkg: override: override pkg) pipkgs.pi-coding-agent config.my.pi.overrides;

  config = {
    home.packages = [ config.my.pi.finalPackage ];

    yq-merge.".pi/agent/settings.json" = {
      generator = builtins.toJSON;
      expr = {
        # Only fullscreen provides prompt navigation.
        tuiMode = "fullscreen";
        fullscreenWheelScrollLines = 1;
        treeFilterMode = "user-only";
      };
    };

    yq-merge.".pi/agent/keybindings.json" = {
      generator = builtins.toJSON;
      expr = {
        "tui.altScreen.lineUp" = "shift+up";
        "tui.altScreen.lineDown" = "shift+down";
        "tui.altScreen.previousPrompt" = "alt+shift+up";
        "tui.altScreen.nextPrompt" = "alt+shift+down";
        "tui.altScreen.search" = "alt+shift+f";
        "tui.altScreen.top" = "alt+shift+left";
        "tui.altScreen.bottom" = "alt+shift+right";
      };
    };

    home.file.".pi/agent/sessions".source = config.lib.file.mkOutOfStoreSymlink ~/Gist/Data/pi/sessions;
  };
}
