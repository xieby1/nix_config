{ pkgs, lib, ... }: {
  home.file.".config/angrr/config.toml".source = let
    example-config_toml = pkgs.runCommand "angrr-example-config.toml" {} ''
      ${pkgs.angrr}/bin/angrr example-config > $out
    '';
    example-config = builtins.fromTOML (builtins.readFile example-config_toml);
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
}
