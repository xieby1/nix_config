{ pkgs, lib, ... }: let
  system = pkgs.stdenv.hostPlatform.system;
  model = import ./model.nix { inherit pkgs; };
  modelName = lib.removePrefix "model.sherpa-onnx." model.modelId;
  vinput = (pkgs.flake-compat {
    src = (import <npins> {input=./sources.json;}).fcitx5-vinput;
  }).defaultNix.packages.${system}.fcitx5-vinput;
  defaults = lib.importJSON "${vinput.src}/data/default-config.json";
in lib.mkIf (builtins.elem system [ "x86_64-linux" "aarch64-linux" ]) {
  home.packages = [ vinput ];
  cachix_packages = [ vinput ];
  i18n.inputMethod.fcitx5.addons = [ vinput ];

  xdg.dataFile."vinput/models/sherpa-onnx/${modelName}".source = model;
  home.file.".config/vinput/config.json".text = builtins.toJSON (lib.recursiveUpdate defaults {
    asr.active_provider = "sherpa-onnx";
    asr.providers = map (p:
      if p.id == "sherpa-onnx" then p // { model = model.modelId; } else p
    ) defaults.asr.providers;
    # 大模型纠错要多等几秒，句子越长越慢，也不一定比原文准确。
    # 纠错不能直接用自定义词库，把词库放进提示词又会增加延迟。
    scenes.active_scene = "__raw__";
  });

  systemd.user.services.vinput-daemon = {
    Unit = {
      Description = "Vinput Voice Input Daemon";
      After = [ "pulseaudio.service" "pipewire-pulse.service" ];
      X-Restart-Triggers = [ "${model}" ];
    };
    Service = {
      Type = "dbus";
      BusName = "org.vinput.Daemon";
      ExecStart = "${vinput}/bin/vinput-daemon";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
