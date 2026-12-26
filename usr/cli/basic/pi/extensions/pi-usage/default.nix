{ config, lib, ... }: let
  sources = import <npins> {input = ./sources.json;};
  usageData = toString ~/Gist/Data/pi/usage;
in {
  home.file.".pi/agent/extensions/pi-usage".source = sources.pi-usage.outPath;

  # Atomic rename replaces files, so link one directory containing both ledgers.
  home.file.".pi/agent/usage".source = config.lib.file.mkOutOfStoreSymlink usageData;

  my.syncthing.Gist-stignore = lib.mkAfter [
    "/Data/pi/usage/skill-usage/*.tmp"
    "/Data/pi/usage/tool-usage/*.tmp"
  ];
}
