{ config, pkgs, lib, ... }:
let
  cfg = config.my.pi.web;
  sources = import <npins> {input = ./sources.json;};
  inherit (config.home) homeDirectory;

  nodejs = pkgs.nodejs_22;

  # NOT ~/.pi-web: that is xing-shuyin's default and upstream's default too.
  dataDir = "${homeDirectory}/.local/state/pi-web";
  port = import ./port.nix;

  basePiWeb = pkgs.buildNpmPackage {
    pname = "pi-web";
    version = sources.pi-web.version;
    src = sources.pi-web;
    patches = [
      ./tree-button.patch
      ./tree-no-tools.patch
      ./files-toggles.patch
      ./code-highlight-all-langs.patch
      # Keep file viewer filename and actions on one row below 640px (upstream stacks them).
      ./viewer-header-line.patch
      # Moonshot rejects Type.Enum (no `type`) and const; emit type:string + enum instead.
      ./scheduled-tasks-moonshot-schema.patch
    ];

    npmDepsFetcherVersion = 2;
    npmDepsHash = "sha256-9UZd0ymPeZCE7VusLLFv3ed24KvgvV+x+71NaYMA8nM=";

    inherit nodejs;
    nativeBuildInputs = [ pkgs.makeWrapper ];

    # Render ```mermaid blocks as diagrams by default instead of the Highlighted code view.
    postPatch = ''
      substituteInPlace pi-web-plugins/mermaid/pi-web-plugin.ts \
        --replace-fail 'languages: ["mermaid"],' 'renderMode: "automatic", languages: ["mermaid"],'
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/node_modules/pi-web $out/bin
      cp -r dist node_modules package.json $out/lib/node_modules/pi-web/
      # npm workspace symlinks point into the relocated build tree; drop dangling ones.
      find $out/lib/node_modules/pi-web/node_modules -type l ! -exec test -e {} \; -delete 2>/dev/null || true
      makeWrapper ${nodejs}/bin/node $out/bin/pi-web          --add-flags "$out/lib/node_modules/pi-web/dist/cli.js"
      makeWrapper ${nodejs}/bin/node $out/bin/pi-web-server   --add-flags "$out/lib/node_modules/pi-web/dist/server/index.js"
      makeWrapper ${nodejs}/bin/node $out/bin/pi-web-sessiond --add-flags "$out/lib/node_modules/pi-web/dist/server/sessiond.js"
      runHook postInstall
    '';
  };

  pi-web = lib.foldl' (pkg: override: override pkg) basePiWeb cfg.overrides;

in
{
  options.my.pi.web = {
    overrides = lib.mkOption {
      type = lib.types.listOf (lib.types.functionTo lib.types.package);
      default = [];
      description = "Package transformations applied left to right to pi-web.";
    };
    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "pi-web after applying my.pi.web.overrides.";
    };
  };

  config = {
    my.pi.web.finalPackage = pi-web;

    home.packages = [ pi-web ];

    # Bundled package provisioning is owned by pi-web's own pi-package-provisioning.json
    # ledger (~/.local/state/pi-web/); it never reinstalls already-provisioned packages.

    # Scope scheduled-tasks to Pi Web sessions: local plugin root for backend/tab,
    # and a thin wrapper extension that only registers tools + SKILL.md when running
    # under pi-web-sessiond (PI_WEB_DATA_DIR). Keeps settings.json and native Pi clean.
    home.file = let pkgDir = "${pi-web}/lib/node_modules/pi-web/dist/pi-packages/scheduled-tasks"; in {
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
    # yq-merge deep-merges attrsets, so UI toggles for other plugins survive.
    yq-merge.".config/pi-web/config.json" = {
      generator = builtins.toJSON;
      expr.plugins."scheduled-tasks" = {
        enabled = true;
        settings.defaultTimezone = "Asia/Shanghai";
      };
    };

    systemd.user.services.pi-web-sessiond = {
      Unit = {
        Description = "pi-web session daemon (owns Pi session runtimes)";
        After = [ "network.target" ];
      };
      Install.WantedBy = [ "default.target" ];
      Service = {
        ExecStart = "${pi-web}/bin/pi-web-sessiond";
        # PI_WEB_ASK_USER=false disables pi-web's built-in `ask_user` customTool.
        # Why: our patched rpiv-ask-user-question extension (extensions/rpiv-mono/
        # ask-user.patch) registers a single tool named `ask_user` in BOTH terminal TUI
        # and pi-web so the model sees one schema and set of guidelines. In pi-web it
        # emits pi-web's native ask envelope (terminate + details.ask), which pi-web's
        # native <ask-user-card>, submit endpoints, and follow-up answer delivery handle.
        # Pi's AgentSession._refreshToolRegistry applies extension tools first and SDK
        # session customTools last (Map.set overwrites), so if pi-web's built-in customTool
        # stayed enabled it would silently shadow our extension's `ask_user` in web.
        # Also in sessiond's env: ask-user.patch checks PI_WEB_DATA_DIR to detect pi-web.
        Environment = [
          "PI_WEB_DATA_DIR=${dataDir}"
          "PI_WEB_ASK_USER=false"
        ];
        # No PATH override: inherit the manager PATH (50-systemd-path.conf) so the
        # embedded terminal gets ~/.nix-profile/bin (pi, node, git, coreutils...).
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    # Web/API restarts do not interrupt in-flight work; the daemon owns the runtimes.
    systemd.user.services.pi-web-web = {
      Unit = {
        Description = "pi-web web/API server";
        After = [ "pi-web-sessiond.service" ];
        Requires = [ "pi-web-sessiond.service" ];
      };
      Install.WantedBy = [ "default.target" ];
      Service = {
        ExecStart = "${pi-web}/bin/pi-web-server";
        # Keep PI_WEB_ASK_USER aligned with pi-web-sessiond above: the web server reads
        # it for Settings UI state (configRoutes marks PI_WEB_ASK_USER as an env override
        # and shows it locked in Settings so the built-in tool is not toggled back on).
        # The actual tool removal happens in sessiond (which builds session customTools).
        Environment = [
          "PI_WEB_PORT=${toString port}"
          "PI_WEB_DATA_DIR=${dataDir}"
          "PI_WEB_ASK_USER=false"
        ];
        Restart = "on-failure";
        RestartSec = 5;
      };
    };
  };
}
