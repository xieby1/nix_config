let
  pkgs = import <nixpkgs> {};
  module = import ./default.nix {
    inherit pkgs;
    config.home.homeDirectory = "/home/test";
  };
  scriptPath = module.systemd.user.services.pi-session-cleanup.Service.ExecStart;
  fixtureResult = builtins.readFile (pkgs.runCommand "pi-session-cleanup-test" {} ''
    mkdir -p "$PWD/store/project-a" "$PWD/store/project-b"
    ${pkgs.coreutils}/bin/touch -d '200 days ago' "$PWD/store/project-a/old.jsonl" "$PWD/store/not-json.txt"
    ${pkgs.coreutils}/bin/touch "$PWD/store/project-b/recent.jsonl"
    ln -s "$PWD/store" "$PWD/sessions-link"

    ${scriptPath} "$PWD/sessions-link"

    {
      echo "old=$([ ! -e "$PWD/store/project-a/old.jsonl" ] && echo gone || echo kept)"
      echo "recent=$([ -e "$PWD/store/project-b/recent.jsonl" ] && echo kept || echo gone)"
      echo "nonjson=$([ -e "$PWD/store/not-json.txt" ] && echo kept || echo gone)"
    } > $out
  '');
in pkgs.lib.debug.throwTestFailures {
  failures = pkgs.lib.runTests {
    test-cleanup-via-symlink-dir = {
      expr = fixtureResult;
      expected = "old=gone\nrecent=kept\nnonjson=kept\n";
    };
    test-timer-and-service-config = {
      expr = {
        type' = module.systemd.user.services.pi-session-cleanup.Service.Type;
        onCalendar = module.systemd.user.timers.pi-session-cleanup.Timer.OnCalendar;
        persistent = module.systemd.user.timers.pi-session-cleanup.Timer.Persistent;
        wantedBy = module.systemd.user.timers.pi-session-cleanup.Install.WantedBy;
      };
      expected = {
        type' = "oneshot";
        onCalendar = "weekly";
        persistent = true;
        wantedBy = [ "timers.target" ];
      };
    };
  };
}
