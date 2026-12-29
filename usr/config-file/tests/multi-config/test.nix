let
  pkgs = import <nixpkgs> {};
  hm = import <home-manager/modules> {
    inherit pkgs;
    configuration = {
      imports = [
        ../../.
        {
          my.configFile.".config/miao.json" = {
            mode = "merge";
            format = pkgs.formats.json {};
            settings.sounds.wang = "wang wang!";
          };
        }
        { my.configFile.".config/miao.json".settings.sounds.miao = "miao miao!"; }
      ];
      home = {stateVersion="25.11"; username="dummy"; homeDirectory="/dummy";};
    };
  };
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  test-multi-config = {
    expr = builtins.fromJSON (builtins.readFile hm.config.home.file.".config/miao.json".source);
    expected.sounds = { miao = "miao miao!"; wang = "wang wang!"; };
  };
}; }
