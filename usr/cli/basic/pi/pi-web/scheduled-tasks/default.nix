{ config, pkgs, ... }:
let
  pkgDir = "${config.my.pi.web.finalPackage}/lib/node_modules/pi-web/dist/pi-packages/scheduled-tasks";
in
{
  # Moonshot strict JSON schema (MFJS) forbids type arrays and const values;
  # emit Type.String({ enum }) instead. Appending here keeps the folded package
  # byte-identical to patching basePiWeb directly.
  my.pi.web.overrides = [
    (pkg: pkg.overrideAttrs (old: {
      patches = (old.patches or []) ++ [ ./moonshot-schema.patch ];
    }))
  ];

  # Scope scheduled-tasks to Pi Web sessions: local plugin root for backend/tab,
  # and a thin wrapper extension that only registers tools + SKILL.md when running
  # under pi-web-sessiond (PI_WEB_DATA_DIR). Keeps settings.json and native Pi clean.
  home.file = {
    ".local/state/pi-web/plugins/scheduled-tasks".source = pkgDir;
    ".pi/agent/extensions/pi-web-scheduled-tasks.ts".text = ''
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

  # defaultEnabled=false upstream; config.json is where plugin switches live.
  # Merge so UI toggles for other plugins survive.
  my.configFile.".config/pi-web/config.json" = {
    mode = "merge";
    format = pkgs.formats.json {};
    settings.plugins."scheduled-tasks" = {
      enabled = true;
      settings.defaultTimezone = "Asia/Shanghai";
    };
  };
}
