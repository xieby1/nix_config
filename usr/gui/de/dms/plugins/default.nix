{ pkgs, ... }: {
  imports = [
    ./bing-wallpaper.nix
    ./unified-taskbar.nix
  ];
  my.configFile.".config/DankMaterialShell/plugin_settings.json" = {
    mode = "merge";
    format = pkgs.formats.json {};
    preOnChange = ''
      if [[ ! -e ~/.config/DankMaterialShell/plugin_settings.json ]]; then
        echo '{}' > ~/.config/DankMaterialShell/plugin_settings.json
      fi
    '';
  };
}
