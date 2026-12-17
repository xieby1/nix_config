{ pkgs ? import <nixpkgs> {} }:
let
  package = import ./package.nix { inherit pkgs; };
  model = import ./synthesis/kokoro/model.nix { inherit pkgs; };
  npinsed = import <npins> { input = ../../sources.json; };
  piWeb = (import ../../pi-web { src = npinsed.pi-web; } {
    inherit pkgs;
    lib = import <home-manager/modules/lib/stdlib-extended.nix> pkgs.lib;
    config.home.homeDirectory = "/home/test";
  }).home.packages;
in pkgs.runCommand "pi-read-aloud-check" {
  nativeBuildInputs = [ pkgs.nodejs ];
  PI_ROOT = "${pkgs.pi-coding-agent}/lib/node_modules/pi-monorepo";
  PI_WEB_ROOT = "${builtins.head piWeb}/lib/node_modules/pi-web";
  READ_ALOUD_PACKAGE = "${package}/lib/node_modules/pi-read-aloud";
  READ_ALOUD_MODEL = model;
  READ_ALOUD_MPV = pkgs.writeShellScript "mpv-null" ''
    exec ${pkgs.mpv-unwrapped}/bin/mpv --ao=null "$@"
  '';
} ''
  export HOME=$TMPDIR/home
  mkdir -p $HOME $out
  # Keep the test report separate so any output from the host process is a failure.
  check_silent() {
    local report=$out/$1.log output=$out/$1-output.log
    if ! node --test --test-isolation=none --test-reporter=spec \
        --test-reporter-destination=$report "$2" > $output 2>&1 || test -s $output; then
      cat $report $output
      exit 1
    fi
    cat $report
  }
  tests=${./.}
  check_silent backend $tests/synthesis/kokoro/test.mjs
  node --test $tests/cli/player.test.mjs > $out/player.log 2>&1 || { cat $out/player.log; exit 1; }
  cat $out/player.log
  node --test $tests/text.test.mjs $tests/cli/reader.test.mjs > $out/controls.log 2>&1 || { cat $out/controls.log; exit 1; }
  cat $out/controls.log
  node --test $tests/synthesis/doubao.test.mjs $tests/synthesis/cache.test.mjs > $out/doubao.log 2>&1 || { cat $out/doubao.log; exit 1; }
  cat $out/doubao.log
  node --test $tests/web/catalog.test.mjs $tests/web/server.test.mjs $tests/web/browser.test.mjs > $out/web.log 2>&1 || { cat $out/web.log; exit 1; }
  cat $out/web.log
  export READ_ALOUD_TEST_HOME=$HOME
  mkdir -p test-bin
  ln -s $READ_ALOUD_MPV test-bin/mpv
  export PATH=$PWD/test-bin:$PATH
  check_silent index $tests/index.test.mjs
  if ! node --test $tests/rpc.test.mjs > $out/rpc.log 2> $out/rpc-stderr.log; then
    cat $out/rpc.log $out/rpc-stderr.log
    exit 1
  fi
  cat $out/rpc.log
  test ! -s $out/rpc-stderr.log
''
