{ pkgs, ... }: {
  my.configFile.".config/DankMaterialShell/clsettings.json" = {
    mode = "merge";
    format = pkgs.formats.json {};
    settings = {
      # default clipboard entries is 100
      maxHistory = 999;
    };
  };
}
