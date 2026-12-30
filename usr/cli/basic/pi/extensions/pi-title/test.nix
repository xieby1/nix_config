let
  pkgs = import <nixpkgs> {};
  module = import ./. {
    inherit pkgs;
    inherit (pkgs) lib;
    ai.default_small = {
      provider = { id = "test-provider"; };
      model = { id = "test-model"; reasoning_options = [{ type = "toggle"; } { type = "effort"; values = [ "low" "high" ]; }]; };
    };
  };
  root = module.home.file.".pi/agent/extensions/pi-title".source;
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  test-installed-entrypoint = {
    expr = builtins.pathExists "${root}/index.ts";
    expected = true;
  };
  test-runtime-dependencies = {
    expr = builtins.attrNames (builtins.fromJSON (builtins.readFile "${root}/package.json")).dependencies;
    expected = [ "jsonc-parser" ];
  };
  test-title-settings = {
    expr = module.my.configFile.".pi/agent/pi-title.jsonc".settings;
    expected = { refreshTurns = 5; model = "test-provider/test-model:low"; };
  };
}; }
