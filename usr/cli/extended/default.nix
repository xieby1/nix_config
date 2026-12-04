{ pkgs, ... }:
let
  sysconfig = (
    # <...> are expression search in NIX_PATH
    if (builtins.tryEval <nixos-config>).success
    then import <nixpkgs/nixos> {}
    else import <nixpkgs/nixos> {configuration={};}
  ).config;
in
{
  imports = [
    ./tmux.nix
    ./gdb.nix
    ./fzf.nix
    ./tldr.nix
  ] ++ [{ # functions & attrs
    home.packages = [pkgs.nix-index];
    home.file.nix_index_database = {
      source = builtins.fetchurl "https://github.com/Mic92/nix-index-database/releases/latest/download/index-${builtins.currentSystem}";
      target = ".cache/nix-index/files";
    };
  }{
    home.packages = with pkgs; [
      cachix
    ];
    home.file.cachix_dhall = {
      source = if (builtins.pathExists ~/Gist/Config/cachix.dhall)
        then ~/Gist/Config/cachix.dhall
        else builtins.toFile "empty-cachix.dhall" "";
      target = ".config/cachix/cachix.dhall";
    };
  }];

  home.packages = with pkgs; [
    # tools
    parallel
    comma
    python3Packages.qrcode
    ## archive
    unar
    ## manage
    (import (import <npins> {input=../server/sources.json;}).circle {inherit pkgs;})
    # htop search in intuitive
    btop
    witr
    nix-tree
    ## text
    ### pdfcrop
    (texliveMinimal.withPackages (p: [p.pdfcrop]))
    pandoc
    poppler-utils # pdftotext
    pdfgrep
    yq-go
    clipboard-jh
    ## compile
    gnumake
    makefile2graph
    remake
    ## draw
    graphviz
    ## - Pros
    ##   - GitHub native support. (GitHub does not support d2, graphviz, etc)
    ## - Cons
    ##   - Not modular (no naming space, all naming are flat!)
    ##   - Cannot control the flowchart rank by edge.
    ##     e.g. a <-- b is same as b --> a. Thus, the layout is fragile.
    mermaid-cli
    figlet
    nyancat
    d2
    ## file system
    file
    # magika # detect file content types with deep learning
    tree
    ## network
    wget
    axel
    bind.dnsutils # nslookup
    netcat
    nload
    nmap
    nethogs
    browser-sync
    ## x11
    xdotool

    # programming
    inotify-tools
    clang-tools
    cmake
    capstone
    scc
    ## https://stackoverflow.com/questions/40165650/how-to-list-all-files-tracked-by-git-excluding-submodules
    (writeShellScriptBin "scc-git" "${scc}/bin/scc $(git grep --cached -l '')")
    ## python
    ( python3.withPackages ( p: with p; [
      ipython
      pydot
      networkx
    ]))
    ## c
    (lib.setPrio # make bintools less prior
      (bintools-unwrapped.meta.priority + 1)
      bintools-unwrapped
    )
    (if builtins.currentSystem == "x86_64-linux"
      then gcc_multi
      else gcc
    )
    ### docs
    stdmanpages
    man-pages
    #gccStdenv
    bear
    ## xml
    libxml2
    ## bash
    bc
    ## nix
    nixos-option
    nix-output-monitor
    ### allow non-nixos access `man configuration.nix`
    # see: nixos/modules/misc/documentation.nix
    #        nixos/doc/manual/default.nix
    sysconfig.system.build.manual.nixos-configuration-reference-manpage
    nurl
    npins
    # runXonY
    qemu
  ];

  programs.eza.enable = true;
  home.shellAliases.ls = "eza";

  home.sessionVariables = {
    NIXPKGS_ALLOW_INSECURE = "1";
    # 解决tmux在nix-on-droid上不显示emoji和中文的问题
    LANG = "C.UTF-8";
  };

  # bash
  programs.bash.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv = {
      enable = true;
    };
  };

  programs.ripgrep = {
    enable = true;
    arguments = [
      "--no-ignore-vcs"
    ];
  };

  programs.command-not-found = {
    enable = true;
    # NixOS channels generate programs.sqlite; nixpkgs-unstable does not.
    # Keep the npins Nixpkgs pin on nixos-unstable for this database.
    dbPath = "${pkgs.npinsed.nixpkgs.outPath}/programs.sqlite";
  };

  programs.bat.enable = true;
  home.shellAliases.cat = "bat -pp";

  # ~/.config/npins/nixpkgs, home-manager, and nix-on-droid are defined in bootstrap/main.sh,
  # because <nixpkgs>, <home-manager>, and <nix-on-droid> are needed to bootstrap
  # nixos-rebuild, home-manager, and nix-on-droid.
  # However,nur are not needed during bootstrap, so they are defined here.
  home.file.nur = {
    target = ".config/npins/nur";
    source = pkgs.npinsed.nur;
  };

  services.podman.enable = true;
}
