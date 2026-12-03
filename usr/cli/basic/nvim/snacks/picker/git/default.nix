{ lib, ... }: let
  inherit (lib.generators) mkLuaInline;
  fugitive = command: mkLuaInline /*lua*/ ''function(picker, item)
    local dir = vim.fn.FugitiveExtractGitDir(item and item.cwd or picker:cwd())
    if dir == "" then return Snacks.notify.warn("Not in a Git repository") end
    picker:close()
    -- :Git rejects -C; pass the picker's Git dir to its command handler instead.
    vim.cmd(vim.fn["fugitive#Command"](-1, -1, 0, 0, "", "${command}", dir))
  end'';
  paneKeys = keys: { input = { inherit keys; }; list = { inherit keys; }; };
in {
  imports = [
    ./log
    ./restore.nix
    ./status.nix
  ];
  my.nvim.snacks.setupArgs.picker = {
    actions = {
      git_commit = fugitive "commit";
      git_push = fugitive "push";
      git_pull = fugitive "pull --ff-only";
    };
    sources.git_status.win = paneKeys {
      C = mkLuaInline ''{ "git_commit", desc = "Commit staged" }'';
    };
    sources.git_log.win = paneKeys {
      P = mkLuaInline ''{ "git_push", desc = "Push" }'';
      p = mkLuaInline ''{ "git_pull", desc = "Pull (ff-only)" }'';
    };
  };
}
