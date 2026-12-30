{ ... }: {
  home.file.".config/DankMaterialShell/plugins/dms-unified-taskbar".source = (import <npins> {input=./sources.json;}).dms-unified-taskbar;
  my.configFile.".config/DankMaterialShell/plugin_settings.json".settings.unifiedTaskbar = {
    enabled = true;
    compactMode = true;
    allMonitors = false;
    iconPadding = 2;
    itemSpacing = 0;
    workspaceSpacing = 0;
  };
}
