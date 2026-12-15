{ pkgs, lib, ... }: let
  system = pkgs.stdenv.hostPlatform.system;
  model = import ./model.nix { inherit pkgs; };
  modelName = lib.removePrefix "model.sherpa-onnx." model.modelId;
  vinput = (pkgs.flake-compat {
    src = (import <npins> {input=./sources.json;}).fcitx5-vinput;
  }).defaultNix.packages.${system}.fcitx5-vinput;
in lib.mkIf (builtins.elem system [ "x86_64-linux" "aarch64-linux" ]) {
  home.packages = [ vinput ];
  cachix_packages = [ vinput ];
  i18n.inputMethod.fcitx5.addons = [ vinput ];

  xdg.dataFile."vinput/models/sherpa-onnx/${modelName}".source = model;
  yq-merge.".config/vinput/config.json" = {
    generator = builtins.toJSON;
    expr.asr = {
      active_provider = "sherpa-onnx";
      providers = [{ id = "sherpa-onnx"; type = "local"; model = model.modelId; }];
    };
    # 大模型纠错要多等几秒，句子越长越慢，也不一定比原文准确。
    # 纠错不能直接用自定义词库，把词库放进提示词又会增加延迟。
    expr.scenes.active_scene = "__raw__";
    yqExtraArgs = "-p json -o json";
    preOnChange = ''
      if [[ ! -e .config/vinput/config.json ]]; then
        run ${pkgs.coreutils}/bin/install -Dm600 \
          ${vinput}/share/vinput/default-config.json .config/vinput/config.json
      fi
      # yq-merge matches arrays by index; move managed entries first without losing others.
      run ${pkgs.yq-go}/bin/yq -p json -o json -i '
        (.asr.providers // []) as $providers |
        .asr.providers = (
          ([$providers[] | select(.id == "sherpa-onnx")] +
            [{"id": "sherpa-onnx"}] | unique_by(.id)) +
          [$providers[] | select(.id != "sherpa-onnx")]
        )
      ' .config/vinput/config.json
    '';
  };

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
