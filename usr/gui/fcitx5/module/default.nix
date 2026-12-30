{ config, lib, pkgs, ... }: {
  options = {
    my.config-fcitx5 = lib.mkOption {
      type = lib.types.attrsOf lib.types.attrs;
      default = {};
      description = ''
        The fcitx5 config files in ~/.config/fcitx5/
        Files are merged into the live configuration by my.configFile.
      '';
    };
  };
  config = {
    my.configFile = lib.mapAttrs (path: attrs: {
      mode = "merge";
      format = pkgs.formats.iniWithGlobalSection {};
      yqExtraArgs = "-o ini -p ini";
      # `yq`'s `--properties-separator '='` only works for properties files, not for INI.
      # So we manually strip spaces around `=`.
      postOnChange = ''sed -i 's/\s\+=\s\+/=/' ${path}'';
    } // attrs) config.my.config-fcitx5;
  };
}
