let
  pkgs = import <nixpkgs> {};
  module = import ./. {
    inherit pkgs;
    lib = pkgs.lib;
    config = {
      home.homeDirectory = "/home/test";
      my.pi.web.overrides = [];
    };
  };
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  test-web-overrides-applied-to-final-package-and-home-packages = {
    expr = let
      evaluated = pkgs.lib.evalModules {
        modules = [
          ./default.nix
          ({ lib, ... }: with lib; {
            options = {
              home.homeDirectory = mkOption { type = types.str; };
              home.packages = mkOption { type = types.listOf types.package; default = []; };
              home.file = mkOption { type = types.attrsOf types.anything; default = {}; };
              my.configFile = mkOption { type = types.attrsOf types.anything; default = {}; };
              systemd.user.services = mkOption { type = types.attrsOf types.anything; default = {}; };
            };
            config.home.homeDirectory = "/home/test";
          })
          { my.pi.web.overrides = [
              (p: p.overrideAttrs (old: { pname = "first-" + old.pname; }))
              (p: p.overrideAttrs (old: { pname = "second-" + old.pname; }))
            ];
          }
        ];
        specialArgs = { inherit pkgs; };
      };
      in {
        drvMatches = evaluated.config.my.pi.web.finalPackage.drvPath
          == (builtins.head evaluated.config.home.packages).drvPath;
        pname = evaluated.config.my.pi.web.finalPackage.pname;
      };
    expected = { drvMatches = true; pname = "second-first-pi-web"; };
  };
  test-imported-scheduled-tasks-patch-is-in-final-package = {
    expr = let
      evaluated = pkgs.lib.evalModules {
        modules = [
          ./default.nix
          ({ lib, ... }: with lib; {
            options = {
              home.homeDirectory = mkOption { type = types.str; };
              home.packages = mkOption { type = types.listOf types.package; default = []; };
              home.file = mkOption { type = types.attrsOf types.anything; default = {}; };
              my.configFile = mkOption { type = types.attrsOf types.anything; default = {}; };
              systemd.user.services = mkOption { type = types.attrsOf types.anything; default = {}; };
            };
            config.home.homeDirectory = "/home/test";
          })
        ];
        specialArgs = { inherit pkgs; };
      };
      finalPkg = evaluated.config.my.pi.web.finalPackage;
      in {
        hasPatch = builtins.elem ./scheduled-tasks/moonshot-schema.patch finalPkg.patches;
        drvMatchesHome = finalPkg.drvPath == (builtins.head evaluated.config.home.packages).drvPath;
      };
    expected = { hasPatch = true; drvMatchesHome = true; };
  };
  # Both daemons must disable pi-web's built-in ask_user so the patched rpiv
  # extension's `ask_user` tool is neither shadowed nor misreported in Settings.
  test-builtin-ask-user-disabled-in-both-services = {
    expr = {
      sessiond = builtins.elem "PI_WEB_ASK_USER=false"
        module.config.systemd.user.services.pi-web-sessiond.Service.Environment;
      web = builtins.elem "PI_WEB_ASK_USER=false"
        module.config.systemd.user.services.pi-web-web.Service.Environment;
    };
    expected = { sessiond = true; web = true; };
  };
}; }
