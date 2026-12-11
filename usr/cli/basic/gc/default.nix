{ ... }: {
  imports = [
    ./angrr.nix
  ];
  nix.gc = {
    automatic = true;
    dates = "weekly";
  };
}
