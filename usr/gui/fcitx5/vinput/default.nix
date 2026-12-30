{ pkgs, lib, ... }: let
  system = pkgs.stdenv.hostPlatform.system;
  pins = import <npins> { input = ./sources.json; };
  # TODO: Switch to pkgs.fcitx5-vinput-lite once nixpkgs packages the latest vinput (>= 3.0.1, upstream dropped flake.nix on main).
  vinput = (pkgs.flake-compat { src = pins.vinput; }).defaultNix.packages.${system}.fcitx5-vinput-lite;
  doubao = {
    id = "provider.doubaoime.streaming";
    type = "command";
    command = "python3";
    args = [ "${pins.vinput-registry}/resources/providers/doubaoime/streaming/entry.py" ];
  };
  defaults = lib.importJSON "${vinput.src}/data/default-config.json";
in lib.mkIf (builtins.elem system [ "x86_64-linux" "aarch64-linux" ]) {
  cachix_packages = [ vinput ];
  i18n.inputMethod.fcitx5.addons = [ vinput ];

  home.file.".config/vinput/config.nix.json" = {
    text = builtins.toJSON (lib.recursiveUpdate defaults {
      # 仅使用豆包在线语音识别。
      asr.active_provider = doubao.id;
      asr.providers = [ doubao ];
      # 大模型纠错要多等几秒，句子越长越慢，也不一定比原文准确。
      # 纠错不能直接用自定义词库，把词库放进提示词又会增加延迟。
      scenes.active_scene = "__raw__";
    });
    # 模板变化时同步到应用读写的 config.json。
    onChange = ''
      run ${pkgs.coreutils}/bin/install -m 600 ~/.config/vinput/config.nix.json ~/.config/vinput/config.json
    '';
  };

  systemd.user.services.vinput-daemon = {
    Unit = {
      Description = "Vinput Voice Input Daemon";
      After = [ "pulseaudio.service" "pipewire-pulse.service" ];
    };
    Service = {
      Type = "dbus";
      BusName = "org.vinput.Daemon";
      ExecStart = "${vinput}/bin/vinput-daemon";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
