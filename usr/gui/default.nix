{ pkgs, ... }: {
  imports = [
    ./mime.nix
    ./kdeconnect.nix
    ./xdot.nix
    ./firefox
    ./warpd.nix
    ./terminal
    ./fonts.nix
    ./cheatsheet_edit.nix
    ./drawio.nix
    ./fcitx5
    ./de
    ./low-battery-notify.nix
    ./xingyao-audio
    ./dingtalk
  ];

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "application/pdf" = [ "org.gnome.Evince.desktop" ];
      "image/jpeg" = [ "org.gnome.Loupe.desktop" ];
      "image/png" = [ "org.gnome.Loupe.desktop" ];
      "image/gif" = [ "org.gnome.Loupe.desktop" ];
      "image/webp" = [ "org.gnome.Loupe.desktop" ];
      "image/tiff" = [ "org.gnome.Loupe.desktop" ];
      "image/bmp" = [ "org.gnome.Loupe.desktop" ];
      "image/svg+xml" = [ "org.gnome.Loupe.desktop" ];
    };
  };

  home.packages = with pkgs; [
    (pkgs.writeShellScriptBin "o" ''nohup xdg-open "$@" &> /dev/null &'')
    libnotify
    # browser
    # dont ask me for keyring chromium-like browsers!
    (chromium.override {commandLineArgs="--password-store=basic";})
  ] ++ [
    # network
  ] ++ pkgs.lib.optionals (builtins.currentSystem=="x86_64-linux") [
    feishu
    wechat
    wemeet
    (pkgs.makeDesktopItem {
      name = "WemeetApp-XWayland";
      desktopName = "WemeetApp-XWayland";
      exec = "wemeet-xwayland %u";
      icon = "wemeet";
      type = "Application";
      terminal = false;
      categories = ["AudioVideo"];
      mimeTypes = ["x-scheme-handler/wemeet"];
    })
  ] ++ [
    # text
    #wpsoffice
    libreoffice
    # pi-attachments reads copied files via wl-paste on Wayland
    wl-clipboard
    # Use wl-clipboard and cf instead of clipboard-jh (cb): upstream needs C++ help to continue development.
    # Its Wayland daemon still steals focus every two seconds: https://github.com/Slackadays/Clipboard/issues/171
    # Noctalia history restores file URIs as plain text: https://github.com/noctalia-dev/noctalia/issues/5739
    (writers.writePython3Bin "cf" {} ''
      import argparse
      import subprocess
      from pathlib import Path

      parser = argparse.ArgumentParser(description="Copy files for GUI paste.")
      parser.add_argument("files", nargs="+", type=Path)
      args = parser.parse_args()
      try:
          uris = [p.resolve(strict=True).as_uri() for p in args.files]
      except OSError as error:
          parser.error(str(error))

      prefix = "${wl-clipboard}"
      cmd = [f"{prefix}/bin/wl-copy", "--type", "text/uri-list"]
      data = "\r\n".join(uris) + "\r\n"
      raise SystemExit(subprocess.run(cmd, input=data.encode()).returncode)
    '')
    # viewer
    evince
    nautilus
    loupe
    gnome-calculator
    surfer
  ] ++ [
    vlc
  ] ++ [
    keepassxc
  ];
}
