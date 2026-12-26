{ pkgs, ... }: {
  home.packages = with pkgs; [
    npins
    (writeShellApplication {
      name = "npinsr";
      runtimeInputs = [ coreutils fd jq npins ];
      text = builtins.readFile ./npinsr.sh;
    })
  ];
}
