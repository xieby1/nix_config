# language checker
{ pkgs, ... }: {
  programs.neovim = {
    initLua = /*lua*/ ''
      vim.lsp.config('harper_ls', {
        settings = {
          ["harper-ls"] = {
            linters = {
              LongSentences = false,
              Spaces = false,
            },
          }
        },
      })
      vim.lsp.enable('harper_ls')
    '';
    extraPackages = [pkgs.harper];
  };
}
