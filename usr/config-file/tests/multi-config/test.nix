let
  pkgs = import <nixpkgs> {};
  evaluate = options: (import <home-manager/modules> {
    inherit pkgs;
    configuration = {
      imports = [
        ../../.
        {
          my.configFile.".config/miao.json" = {
            format = pkgs.formats.json {};
            settings.sounds.wang = "wang wang!";
          } // options;
        }
        { my.configFile.".config/miao.json".settings.sounds.miao = "miao miao!"; }
      ];
      home = {stateVersion="25.11"; username="dummy"; homeDirectory="/dummy";};
    };
  }).config.home.file.".config/miao.json";
  generated = evaluate {};
  merged = evaluate { mode = "merge"; };
  contents = file: builtins.fromJSON (builtins.readFile file.source);
  settings.sounds = { miao = "miao miao!"; wang = "wang wang!"; };
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  test-generate-by-default = {
    expr = { inherit (generated) target onChange; settings = contents generated; };
    expected = { target = ".config/miao.json"; onChange = ""; inherit settings; };
  };
  test-merge-multi-config = {
    expr = contents merged;
    expected = settings;
  };
  test-reject-merge-options = {
    expr = map (key: let
      file = evaluate { mode = "generate"; ${key} = "unexpected"; };
    in (builtins.tryEval file.target).success) [ "preOnChange" "postOnChange" "yqExtraArgs" ];
    expected = [ false false false ];
  };
}; }
