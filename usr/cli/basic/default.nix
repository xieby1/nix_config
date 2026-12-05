{
  enableExtendedCLI
}: # local args
{ lib, ... }: {
  imports = [
    ./starship.nix
    ./zsh
    ./git
    ./clash
    ./tailscale
    ./ssh.nix
    (lib.modules.importApply ./nvim {inherit enableExtendedCLI;})
    (lib.modules.importApply ./pi {inherit enableExtendedCLI;})
    ./syncthing.nix
    ./gc.nix
  ];
  home.stateVersion = "25.05";

  news.display = "silent";

  programs.zsh.envExtra = /*bash*/ ''
    . ${toString ../../../scripts/bootstrap/main.sh}
  '';
}
