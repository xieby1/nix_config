let
  pkgs = import <nixpkgs> {};
  module = import ./. {
    inherit pkgs;
    config.home.homeDirectory = "/home/test";
  };
  pkgDir = "${builtins.head module.home.packages}/lib/node_modules/pi-web/dist/pi-packages/scheduled-tasks";
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  test-scheduled-tasks-piweb-only-plugin-and-wrapper = {
    expr = {
      plugin = builtins.toString module.home.file.".local/state/pi-web/plugins/scheduled-tasks".source;
      wrapper = module.home.file.".pi/agent/extensions/pi-web-scheduled-tasks.ts".text;
      noGlobalExt = module.home.file ? ".pi/agent/extensions/scheduled-tasks";
      noGlobalSkill = module.home.file ? ".pi/agent/skills/scheduled-tasks";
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
    expr = module.yq-merge.".config/pi-web/config.json".expr.plugins."scheduled-tasks";
    expected = { enabled = true; settings.defaultTimezone = "Asia/Shanghai"; };
  };
  # Both daemons must disable pi-web's built-in ask_user so the patched rpiv
  # extension's `ask_user` tool is neither shadowed nor misreported in Settings.
  test-builtin-ask-user-disabled-in-both-services = {
    expr = {
      sessiond = builtins.elem "PI_WEB_ASK_USER=false"
        module.systemd.user.services.pi-web-sessiond.Service.Environment;
      web = builtins.elem "PI_WEB_ASK_USER=false"
        module.systemd.user.services.pi-web-web.Service.Environment;
    };
    expected = { sessiond = true; web = true; };
  };
}; }
