# language checker
{ pkgs, ... }: {
  programs.neovim = {
    initLua = "vim.lsp.enable('harper_ls')\n";
    extraPackages = [pkgs.harper];
  };
}
