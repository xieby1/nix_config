let
  pkgs = import <nixpkgs> { };
  inherit (pkgs) lib;
  evaluated = import <home-manager/modules> {
    inherit pkgs;
    configuration = {
      imports = [ ./cli.nix ];
      programs.zsh.enable = true;
      home = {
        username = "test";
        homeDirectory = "/tmp/lazygit-shell-test";
        stateVersion = "25.05";
      };
    };
  };
  initContent = evaluated.config.programs.zsh.initContent;
  entryLua =
    lib.concatStrings (lib.take 1 (lib.drop 1 (lib.splitString "luafile \"" initContent)));
  entryPath = builtins.head (lib.splitString "\"" entryLua);
in
lib.debug.throwTestFailures {
  failures = lib.runTests {
    test-lazygit-module-imports-shell-entry = {
      expr = builtins.elem ./cli.nix ((import ./default.nix { inherit pkgs; inherit (pkgs) lib; config = { }; }).imports);
      expected = true;
    };
    test-zsh-function-routes-args-to-real-binary = {
      expr = lib.hasInfix ''command lazygit "$@"'' initContent;
      expected = true;
    };
    test-entry-lua-is-luajit-parseable = {
      expr =
        let
          parse = pkgs.runCommand "parse-lazygit-entry" { nativeBuildInputs = [ pkgs.luajit ]; } ''
            luajit -e "assert(loadfile(arg[1]))" ${entryPath}
            touch $out
          '';
        in
        builtins.pathExists parse;
      expected = true;
    };
  };
}
