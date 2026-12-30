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
  vinput = builtins.filter (p: lib.getName p == "fcitx5-vinput-lite") cfg.i18n.inputMethod.fcitx5.addons;
  daemon = cfg.systemd.user.services.vinput-daemon or {};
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
  test-no-local-model = {
    expr = builtins.filter (lib.hasPrefix "vinput/models/") (builtins.attrNames cfg.xdg.dataFile);
    expected = [];
  };
  test-config = let
    file = cfg.home.file.".config/vinput/config.nix.json";
    settings = builtins.fromJSON (builtins.unsafeDiscardStringContext file.text);
    provider = lib.findFirst (p: p.id == settings.asr.active_provider) {} settings.asr.providers;
  in {
    expr = {
      writableConfig = file.onChange != "" && !(cfg.home.file ? ".config/vinput/config.json");
      inherit (provider) id type command;
      providers = map (p: p.id) settings.asr.providers;
      script = builtins.length provider.args == 1 && builtins.pathExists (builtins.head provider.args);
      inherit (settings.scenes) active_scene;
      llm = settings.llm.providers;
      boundScenes = builtins.filter (s: s ? provider_id) settings.scenes.definitions;
    };
    expected = {
      writableConfig = true;
      id = "provider.doubaoime.streaming";
      type = "command";
      command = "python3";
      providers = [ "provider.doubaoime.streaming" ];
      script = true;
      active_scene = "__raw__";
      llm = [];
      boundScenes = [];
    };
  };
}; }
