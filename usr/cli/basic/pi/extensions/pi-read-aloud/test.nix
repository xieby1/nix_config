let
  pkgs = import <nixpkgs> {};
  inherit (pkgs) lib;
  evaluate = packages: (lib.evalModules {
    specialArgs.pkgs = packages;
    modules = [
      {
        options.home.file = lib.mkOption { type = lib.types.attrsOf lib.types.anything; default = {}; };
        options.home.packages = lib.mkOption { type = lib.types.listOf lib.types.package; default = []; };
        options.my.configFile = lib.mkOption { type = lib.types.attrsOf lib.types.anything; default = {}; };
      }
      ./default.nix
    ];
  }).config;
  cfg = evaluate pkgs;
  unsupported = evaluate (pkgs // { stdenv = pkgs.stdenv // { hostPlatform.system = "x86_64-darwin"; }; });
in lib.debug.throwTestFailures { failures = lib.runTests {
  test-installed-files = {
    expr = builtins.attrNames cfg.home.file;
    expected = [ ".local/state/pi-web/plugins/pi-read-aloud" ".pi/agent/extensions/pi-read-aloud" ".pi/models/tts/kokoro-multi-lang-v1_1" ];
  };
  test-extension-entrypoint-built = {
    expr = builtins.pathExists "${cfg.home.file.".pi/agent/extensions/pi-read-aloud".source}/index.ts";
    expected = true;
  };
  test-tutor-shortcut-enabled-locally = {
    expr = cfg.my.configFile.".pi/agent/pi-read-aloud.json".settings;
    expected = { tutorShortcut = true; };
  };
  test-mpv-installed = { expr = cfg.home.packages; expected = [ pkgs.mpv-unwrapped ]; };
  test-unsupported-platform-stays-disabled = {
    expr = { home.file = unsupported.home.file; home.packages = unsupported.home.packages; my.configFile = unsupported.my.configFile; };
    expected = { home.file = {}; home.packages = []; my.configFile = {}; };
  };
}; }
