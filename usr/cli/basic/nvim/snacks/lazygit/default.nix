{ pkgs, lib, config, ... }:
let
  nvim_yml = (pkgs.formats.yaml {}).generate "lazygit-nvim-config" config.my.nvim.snacks.lazygit.settings;
in
{
  imports = [
    ./config
    ./cli.nix
  ];

  options = {
    my.nvim.snacks.lazygit.extraLuaConfig = lib.mkOption {
      default = "";
      type = lib.types.lines;
    };
    # Why add a lazygit.settings instead of use snacks lazygit config?
    # Because: snacks.nvim-lazygit.txt specifies: snacks does NOT have a full yaml parser, so native yaml is safer.
    my.nvim.snacks.lazygit.settings = lib.mkOption {
      default = {};
      type = (pkgs.formats.yaml {}).type;
    };
  };
  config = {
    my.nvim.snacks.extraLuaConfig = /*lua*/ ''
      do
        -- Loaded after ~/.config/lazygit/config.yml only when lazygit runs inside Neovim (via LG_CONFIG_FILE),
        -- so native lazygit keeps its stock <enter>. Kept out of Snacks' lazygit.config because Snacks' minimal
        -- YAML writer cannot serialize a list of tables (customCommands).
        local cfg_dir = (vim.env.XDG_CONFIG_HOME or (vim.env.HOME .. '/.config')) .. '/lazygit'
        local files = {}
        if vim.uv.fs_stat(cfg_dir .. '/config.yml') then
          table.insert(files, cfg_dir .. '/config.yml')
        end
        table.insert(files, '${nvim_yml}')
        vim.env.LG_CONFIG_FILE = table.concat(files, ',')

        ${config.my.nvim.snacks.lazygit.extraLuaConfig}
      end
    '';
  };
}
