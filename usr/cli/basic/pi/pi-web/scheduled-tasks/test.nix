let
  pkgs = import <nixpkgs> {};
  lib = pkgs.lib;
  stubPkg = pkgs.hello;
  module = import ./. {
    inherit pkgs;
    config = { my.pi.web.finalPackage = stubPkg; };
  };
  evaluated = lib.evalModules {
    specialArgs = { inherit pkgs; };
    modules = [
      ./default.nix
      ({ lib, ... }: with lib; {
        options = {
          my.pi.web.overrides = mkOption { type = types.listOf (types.functionTo types.package); default = []; };
          my.pi.web.finalPackage = mkOption { type = types.package; };
          home.file = mkOption { type = types.attrsOf types.anything; default = {}; };
          my.configFile = mkOption { type = types.attrsOf types.anything; default = {}; };
        };
        config.my.pi.web.finalPackage = stubPkg;
      })
    ];
  };
  evaluatedCfg = evaluated.config;
  pkgDir = "${stubPkg}/lib/node_modules/pi-web/dist/pi-packages/scheduled-tasks";
  patchedPkg = (builtins.head module.my.pi.web.overrides) pkgs.hello;
in lib.debug.throwTestFailures {
  failures = lib.runTests {
    test-override-appends-moonshot-patch = {
      expr = {
        overridesCount = builtins.length module.my.pi.web.overrides;
        lastPatch = lib.last patchedPkg.patches;
        lastPatchName = baseNameOf (lib.last patchedPkg.patches);
      };
      expected = {
        overridesCount = 1;
        lastPatch = ./moonshot-schema.patch;
        lastPatchName = "moonshot-schema.patch";
      };
    };
    test-plugin-symlink-and-pi-web-only-wrapper-use-final-package = {
      expr = {
        plugin = builtins.toString evaluatedCfg.home.file.".local/state/pi-web/plugins/scheduled-tasks".source;
        wrapper = evaluatedCfg.home.file.".pi/agent/extensions/pi-web-scheduled-tasks.ts".text;
      };
      expected = {
        plugin = pkgDir;
        wrapper = ''
          import scheduledTasks from "${pkgDir}/extensions/index.js";

          export default function (pi) {
            if (!process.env.PI_WEB_DATA_DIR) return;
            scheduledTasks(pi);
            pi.on("resources_discover", () => ({
              skillPaths: ["${pkgDir}/skills"],
            }));
          }
        '';
      };
    };
    test-config-json-enables-scheduled-tasks = {
      expr = evaluatedCfg.my.configFile.".config/pi-web/config.json".settings.plugins."scheduled-tasks";
      expected = { enabled = true; settings.defaultTimezone = "Asia/Shanghai"; };
    };
  };
}
