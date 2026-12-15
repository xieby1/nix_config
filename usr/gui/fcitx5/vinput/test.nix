let
  pkgs = import <nixpkgs> {};
  inherit (pkgs) lib;
  hm = import <home-manager/modules> {
    inherit pkgs;
    configuration = {
      imports = [ ../. ../../../yq-merge ../../../cachix-push.nix ];
      home = { stateVersion = "25.11"; username = "dummy"; homeDirectory = "/dummy"; };
    };
  };
  cfg = hm.config;
  vinput = builtins.filter (p: lib.getName p == "fcitx5-vinput") cfg.i18n.inputMethod.fcitx5.addons;
  daemon = cfg.systemd.user.services.vinput-daemon or {};
in lib.debug.throwTestFailures { failures = lib.runTests {
  test-addon = {
    expr = builtins.length vinput;
    expected = 1;
  };
  test-cli-and-gui-package = {
    expr = vinput != [] && builtins.elem (builtins.head vinput) cfg.home.packages;
    expected = true;
  };
  test-daemon = {
    expr = {
      type = daemon.Service.Type or null;
      bus = daemon.Service.BusName or null;
      after = daemon.Unit.After or [];
      wantedBy = daemon.Install.WantedBy or [];
    };
    expected = {
      type = "dbus";
      bus = "org.vinput.Daemon";
      after = [ "pulseaudio.service" "pipewire-pulse.service" ];
      wantedBy = [ "default.target" ];
    };
  };
  test-daemon-executable = {
    expr = vinput != [] && (daemon.Service.ExecStart or []) == [ "${builtins.head vinput}/bin/vinput-daemon" ];
    expected = true;
  };
  test-unsupported-system = let
    unsupported = import <home-manager/modules> {
      pkgs = import <nixpkgs> { system = "riscv64-linux"; };
      configuration = {
        imports = [ ./. ../../../cachix-push.nix ];
        home = { stateVersion = "25.11"; username = "dummy"; homeDirectory = "/dummy"; };
      };
    };
  in {
    expr = {
      addons = unsupported.config.i18n.inputMethod.fcitx5.addons;
      daemon = unsupported.config.systemd.user.services ? vinput-daemon;
    };
    expected = { addons = []; daemon = false; };
  };
  test-managed-model = {
    expr = let
      model = cfg.xdg.dataFile."vinput/models/sherpa-onnx/x-asr-960ms-streaming-zipformer-transducer-zh-en-punct-int8".source or null;
    in model != null && (let
      manifest = builtins.fromJSON (builtins.readFile (model + "/vinput-model.json"));
    in manifest.backend == "sherpa-streaming"
      && manifest.runtime == "online"
      && manifest.language == "zh_en"
      && !(manifest.model ? sense_voice)
      && lib.all (file: builtins.pathExists (model + "/${file}")) [
        manifest.model.tokens manifest.model.bpe_vocab
        manifest.model.transducer.encoder manifest.model.transducer.decoder manifest.model.transducer.joiner
      ]);
    expected = true;
  };
  test-sensevoice-no-longer-managed = {
    expr = cfg.xdg.dataFile ? "vinput/models/sherpa-onnx/sense-voice-zh-en-ja-ko-yue-int8";
    expected = false;
  };
  test-config = let
    file = cfg.home.file.".config/vinput/config.json";
    settings = builtins.fromJSON file.text;
    provider = lib.findFirst (p: p.id == settings.asr.active_provider) {} settings.asr.providers;
  in {
    expr = {
      inherit (file) target;
      inherit (provider) id type model;
      inherit (settings.scenes) active_scene;
      llm = settings.llm.providers;
      boundScenes = builtins.filter (s: s ? provider_id) settings.scenes.definitions;
    };
    expected = {
      target = ".config/vinput/config.json";
      id = "sherpa-onnx";
      type = "local";
      model = "model.sherpa-onnx.x-asr-960ms-streaming-zipformer-transducer-zh-en-punct-int8";
      active_scene = "__raw__";
      llm = [];
      boundScenes = [];
    };
  };
  test-existing-addons = {
    expr = lib.all (p: builtins.elem p cfg.i18n.inputMethod.fcitx5.addons) [
      pkgs.qt6Packages.fcitx5-chinese-addons pkgs.fcitx5-pinyin-zhwiki
      pkgs.fcitx5-mozc-ut pkgs.fcitx5-hangul
    ];
    expected = true;
  };
}; }
