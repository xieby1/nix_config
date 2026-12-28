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
  pkgDir = "${builtins.head module.config.home.packages}/lib/node_modules/pi-web/dist/pi-packages/scheduled-tasks";
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  test-scheduled-tasks-piweb-only-plugin-and-wrapper = {
    expr = {
      plugin = builtins.toString module.config.home.file.".local/state/pi-web/plugins/scheduled-tasks".source;
      wrapper = module.config.home.file.".pi/agent/extensions/pi-web-scheduled-tasks.ts".text;
      noGlobalExt = module.config.home.file ? ".pi/agent/extensions/scheduled-tasks";
      noGlobalSkill = module.config.home.file ? ".pi/agent/skills/scheduled-tasks";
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
      noGlobalExt = false;
      noGlobalSkill = false;
    };
  };
  test-scheduled-tasks-config-enabled = {
    expr = module.config.yq-merge.".config/pi-web/config.json".expr.plugins."scheduled-tasks";
    expected = { enabled = true; settings.defaultTimezone = "Asia/Shanghai"; };
  };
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
              yq-merge = mkOption { type = types.attrsOf types.anything; default = {}; };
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
