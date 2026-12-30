{ config, pkgs, ... }:
let
  cleanup = pkgs.writeShellScript "pi-session-cleanup" ''
    set -euo pipefail
    sessions_dir="''${1:-${config.home.homeDirectory}/.pi/agent/sessions}"
    [ -d "$sessions_dir" ] || exit 0
    # -L follows the ~/.pi/agent/sessions symlink; mtime tracks last appended entry.
    ${pkgs.findutils}/bin/find -L "$sessions_dir" -type f -name '*.jsonl' -mtime +180 -print -delete
  '';
in {
  systemd.user.services.pi-session-cleanup = {
    Unit.Description = "Remove Pi sessions older than 180 days";
    Service = {
      Type = "oneshot";
      ExecStart = "${cleanup}";
    };
  };

  systemd.user.timers.pi-session-cleanup = {
    Unit.Description = "Weekly cleanup of old Pi sessions";
    Timer = {
      OnCalendar = "weekly";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
