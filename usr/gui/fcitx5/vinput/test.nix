let
  pkgs = import <nixpkgs> {};
  inherit (pkgs) lib;
  hm = import <home-manager/modules> {
    inherit pkgs;
    configuration = {
      imports = [ ../. ../../../config-file ../../../cachix-push.nix ];
      home = { stateVersion = "25.11"; username = "dummy"; homeDirectory = "/dummy"; };
    };
  };
  cfg = hm.config;
  vinput = builtins.filter (p: lib.getName p == "fcitx5-vinput") cfg.i18n.inputMethod.fcitx5.addons;
  daemon = cfg.systemd.user.services.vinput-daemon or {};
  modelName = "x-asr-960ms-streaming-zipformer-transducer-zh-en-punct-int8";
in lib.debug.throwTestFailures { failures = lib.runTests {
  test-addon = {
    expr = builtins.length vinput;
    expected = 1;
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
      modelPath = "vinput/models/sherpa-onnx/${modelName}";
      models = builtins.filter (lib.hasPrefix "vinput/models/") (builtins.attrNames cfg.xdg.dataFile);
      model = cfg.xdg.dataFile.${modelPath}.source;
      manifest = lib.importJSON (model + "/vinput-model.json");
    in models == [ modelPath ]
      && manifest.backend == "sherpa-streaming"
      && manifest.runtime == "online"
      && manifest.language == "zh_en"
      && lib.all (file: builtins.pathExists (model + "/${file}")) [
        manifest.model.tokens manifest.model.bpe_vocab
        manifest.model.transducer.encoder manifest.model.transducer.decoder manifest.model.transducer.joiner
      ];
    expected = true;
  };
  test-config = let
    file = cfg.home.file.".config/vinput/config.nix.json";
    settings = builtins.fromJSON (builtins.unsafeDiscardStringContext file.text);
    provider = lib.findFirst (p: p.id == settings.asr.active_provider) {} settings.asr.providers;
    local = lib.findFirst (p: p.id == "sherpa-onnx" && p.type == "local") {} settings.asr.providers;
  in {
    expr = {
      writableConfig = file.onChange != "" && !(cfg.home.file ? ".config/vinput/config.json");
      inherit (provider) id type command;
      script = builtins.length provider.args == 1 && builtins.pathExists (builtins.head provider.args);
      inherit (local) model;
      inherit (settings.scenes) active_scene;
      llm = settings.llm.providers;
      boundScenes = builtins.filter (s: s ? provider_id) settings.scenes.definitions;
    };
    expected = {
      writableConfig = true;
      id = "provider.doubaoime.streaming";
      type = "command";
      command = "python3";
      script = true;
      model = "model.sherpa-onnx.${modelName}";
      active_scene = "__raw__";
      llm = [];
      boundScenes = [];
    };
  };
}; }
