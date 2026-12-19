let
  pkgs = import <nixpkgs> {};
  inherit (pkgs) lib;
  evaluate = packages: (lib.evalModules {
    specialArgs.pkgs = packages;
    modules = [
      {
        options.home.file = lib.mkOption { type = lib.types.attrsOf lib.types.anything; default = {}; };
        options.home.packages = lib.mkOption { type = lib.types.listOf lib.types.package; default = []; };
        options.yq-merge = lib.mkOption { type = lib.types.attrsOf lib.types.anything; default = {}; };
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
  test-auditioned-model-preserved = {
    expr = toString (cfg.home.file.".pi/models/tts/kokoro-multi-lang-v1_1".source or "missing");
    expected = toString (import ./synthesis/kokoro/model.nix { inherit pkgs; });
  };
  test-mpv-installed = { expr = cfg.home.packages; expected = [ pkgs.mpv-unwrapped ]; };
  test-no-global-settings-overrides = { expr = cfg.yq-merge; expected = {}; };
  test-unsupported-platform-stays-disabled = { expr = unsupported.home.file; expected = {}; };
}; }
