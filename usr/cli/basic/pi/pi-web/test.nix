let
  pkgs = import <nixpkgs> {};
  module = import ./. {
    inherit pkgs;
    config.home.homeDirectory = "/home/test";
  };
in pkgs.lib.debug.throwTestFailures { failures = pkgs.lib.runTests {
  # Both daemons must disable pi-web's built-in ask_user so the patched rpiv
  # extension's `ask_user` tool is neither shadowed nor misreported in Settings.
  test-builtin-ask-user-disabled-in-both-services = {
    expr = {
      sessiond = builtins.elem "PI_WEB_ASK_USER=false"
        module.systemd.user.services.pi-web-sessiond.Service.Environment;
      web = builtins.elem "PI_WEB_ASK_USER=false"
        module.systemd.user.services.pi-web-web.Service.Environment;
    };
    expected = { sessiond = true; web = true; };
  };
}; }
