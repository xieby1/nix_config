{ config, lib, pkgs, ... }: {
  imports = [
    ./emoji
    ./settings.nix
    ./plugins
  ];
  # Patch pkgs.noctalia for changes that require compilation. For installed assets or
  # launch behavior, extend noctalia-wrapped instead so the binary can be reused.
  nixpkgs.overlays = lib.mkBefore [
    (final: prev: {
      noctalia-wrapped = final.symlinkJoin {
        pname = "noctalia-wrapped";
        inherit (final.noctalia) version;
        paths = [ final.noctalia ];
        meta.mainProgram = "noctalia";
      };
    })
  ];
  programs.noctalia = {
    enable = true;
    package = pkgs.noctalia-wrapped;
  };
  cachix_packages = [ config.programs.noctalia.package ];
  xdg.desktopEntries.noctalia-settings = {
    name = "Noctalia Settings";
    exec = "noctalia msg settings-open";
    icon = "noctalia";
  };
}
