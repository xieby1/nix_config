{ ... }: {
  home.file.".config/DankMaterialShell/plugins/wallpaperBing".source = (import <npins> {input=./sources.json;}).DankPluginBingWallpaper;
  my.configFile.".config/DankMaterialShell/plugin_settings.json".settings.wallpaperBing.enabled = true;
}
