{ pkgs, lib, ... }:
let
  sources = import <npins> { input = ./sources.json; };
  isSupported = builtins.elem pkgs.stdenv.hostPlatform.system [ "x86_64-linux" "aarch64-linux" ];
in {
  imports = [ (sources.pi-read-aloud + "/module.nix") ];

  # Opt in to Alt+C for the locally patched pi-language-tutor review events.
  my.configFile = lib.mkIf isSupported {
    ".pi/agent/pi-read-aloud.json" = {
      mode = "merge";
      format = pkgs.formats.json {};
      settings.tutorShortcut = true;
    };
  };
}
