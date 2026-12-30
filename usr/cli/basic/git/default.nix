{ pkgs, ... }: {
  imports = [
    ./gh.nix
    ./lazygit
  ];
  home.packages = with pkgs; [
    mr
    git-quick-stats
  ];
  programs.git = {
    enable = true;
    package = pkgs.gitFull;
    settings = {
      core = {
        editor = "vim";
      };
      commit.verbose = true;
      credential.helper = "store";
      init.defaultBranch = "main";
      user = {
        email = "xieby1@outlook.com";
        name = "xieby1";
      };
      protocol.file.allow = "always";
      # Used when this account serves Git repos over SSH, e.g. Nix/npins
      # fetching a pinned commit that is not advertised by any branch or tag.
      uploadpack.allowAnySHA1InWant = true;
    };
    lfs.enable = true;
  };
  systemd.user.tmpfiles.rules = [
    "L? %h/.mrconfig - - - - %h/Gist/Config/mrconfig"
  ];
  # mr status not work in non-home dir
  home.shellAliases.mr = "mr -d ~";
}
