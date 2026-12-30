#MC # git-wip: auto wip branch
{ pkgs, ... }:
let
  src = (import <npins> { input = ./sources.json; }).git-wip;
  git-wip = pkgs.callPackage (src + "/nix/package.nix") {
    inherit pkgs;
    version = "0.4-b1b9501";
  };
  git-wip-plugin = pkgs.vimUtils.buildVimPlugin {
    name = "git-wip";
    inherit src;
    # Silence the success message on every :w; failure warnings still notify.
    # Skip buffers outside a git work tree (also matches .git files for worktrees/submodules).
    postPatch = ''
      substituteInPlace lua/git-wip/init.lua \
        --replace-fail '    vim.notify(msg, vim.log.levels.INFO)' "" \
        --replace-fail 'function M.GitWipBufWritePost()' \
          'function M.GitWipBufWritePost() local p = vim.api.nvim_buf_get_name(0); if p ~= "" and #vim.fs.find(".git", { path = vim.fs.dirname(p), upward = true }) == 0 then return end'
    '';
  };
in {
  cachix_packages = [ git-wip ];

  home.packages = [ git-wip ];

  programs.neovim.plugins = [{
    plugin = git-wip-plugin;
    type = "lua";
    config = /*lua*/''
      require("git-wip").setup({
        untracked = true,
      })
    '';
  }];
}
