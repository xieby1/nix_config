{ pkgs, lib, config, ... }: let
  angrr-with-config = pkgs.symlinkJoin {
    name = "angrr-with-config";
    paths = [ pkgs.angrr ];
    meta.mainProgram = "angrr";
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      rm $out/bin/angrr
      makeWrapper ${pkgs.angrr}/bin/angrr $out/bin/angrr --append-flags '-c ${config.home.homeDirectory}/.config/angrr/config.toml'
    '';
  };
in {
  home.packages = [ angrr-with-config ];

  home.file.".config/angrr/config.toml".source = let
    example-config_toml = pkgs.runCommand "angrr-example-config.toml" {} ''
      ${pkgs.angrr}/bin/angrr example-config > $out
    '';
    example-config = fromTOML (builtins.readFile example-config_toml);
    config = lib.recursiveUpdate example-config {
      # The [profile-policies.system].enable is false by default. which is good

      profile-policies.user = {
        enable = true;
        keep-since = "14d";
        profile-paths = example-config.profile-policies.user.profile-paths ++ [
          "~/.local/state/nix/profiles/home-manager"
        ];
      };
    };
    config_toml = (pkgs.formats.toml {}).generate "config.toml" config;
  in config_toml;

  systemd.user.services.angrr = {
    Unit.Description = "Auto Nix GC root retention";
    Service = {
      Type = "oneshot";
      ExecStart = lib.escapeShellArgs [
        "${angrr-with-config}/bin/angrr"
        "--config"
        "${config.home.homeDirectory}/.config/angrr/config.toml"
        "run"
        "--no-prompt"
      ];
    };
  };

  systemd.user.timers.angrr = {
    Unit.Description = "Clean stale Nix GC roots weekly";
    Timer = {
      OnCalendar = "weekly";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
