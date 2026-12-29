let
  pkgs = import <nixpkgs> {};
  hm = import <home-manager/modules> {
    inherit pkgs;
    configuration = {
      imports = [../../.];
      home = {stateVersion="25.11"; username="dummy"; homeDirectory="/dummy";};
      # Config to be tested
      my.configFile.".config/miao.json" = {
        mode = "merge";
        format = pkgs.formats.json {};
        settings = { miao = "miao miao!"; };
        preOnChange = ''
          echo pre >> hooks
        '';
        postOnChange = ''
          echo post >> hooks
        '';
      };
    };
  };
  file = hm.config.home.file.".config/miao.json";
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  test-target = {
    expr = file.target;
    expected = ".config/yq-merge.miao.json";
  };
  test-create-and-merge = let
    home = pkgs.runCommand "config-file-json" {} ''
      export HOME=$out
      mkdir -p "$HOME/.config"
      cd "$HOME"
      ln -s ${file.source} ${file.target}
      run() { "$@"; }
      ${file.onChange}
      cp .config/miao.json first.json
      echo '{"miao":"old","local":true}' > .config/miao.json
      ${file.onChange}
      test "$(cat hooks)" = $'pre\npost\npre\npost'
    '';
  in {
    expr = map (name: builtins.fromJSON (builtins.readFile "${home}/${name}")) [ "first.json" ".config/miao.json" ];
    expected = [ { miao = "miao miao!"; } { miao = "miao miao!"; local = true; } ];
  };
}; }
