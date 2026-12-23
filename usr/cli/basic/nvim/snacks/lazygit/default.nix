{ pkgs, ... }:
let
  # Loaded after ~/.config/lazygit/config.yml only when lazygit runs inside Neovim (via LG_CONFIG_FILE),
  # so native lazygit keeps its stock <enter>. Kept out of Snacks' lazygit.config because Snacks' minimal
  # YAML writer cannot serialize a list of tables (customCommands).
  nvimLazygitConfig = (pkgs.formats.yaml { }).generate "lazygit-nvim.yml" {
    customCommands = [
      {
        key = "<enter>";
        context = "files";
        command = ''{{ if .SelectedFile }}P="$(git rev-parse --show-toplevel)/"{{ quote .SelectedFile.Name }}; B=$(printf %s "$P" | base64 | tr -d '\n'); nvim --server "$NVIM" --remote-expr "luaeval('_G.SnacksLazygitNvim.open_file(vim.base64.decode(_A[1]))', ['$B'])"{{ end }}'';
        output = "none";
        description = "Open file in Neovim at first diff hunk";
      }
      {
        key = "<enter>";
        context = "commits";
        command = ''{{ if .SelectedCommit }}nvim --server "$NVIM" --remote-expr "luaeval('_G.SnacksLazygitNvim.open_commit(_A[1])', ['{{ .SelectedCommit.Hash }}'])"{{ end }}'';
        output = "none";
        description = "Open commit diff in Neovim (gitsigns)";
      }
    ];
    # Native Enter (drill into commit files / focus diff) stays available on I and <enter> outside files/commits.
    keybinding.universal.goInto = [ "<enter>" "I" ];
  };
in
{
  my.nvim.snacks.setupArgs = {
    styles = {
      lazygit = {
        width = 0; # full
        height = 0; # full
      };
    };
    lazygit.config.gui = {
      nerdFontsVersion = "";
      # Ghostty draws the cells of Neovim's terminal, even though lazygit queries libvterm.
      commitGraphStyle = "detailed";
    };
    lazygit.config.os = {
      # From the file list, quit LazyGit and open the file in the current window instead of a new tab.
      edit = ''nvim --server "$NVIM" --remote-send "q" && nvim --server "$NVIM" --remote {{filename}}'';
      # From a diff, use the same window and jump to the selected line.
      editAtLine = ''nvim --server "$NVIM" --remote-send "q" && nvim --server "$NVIM" --remote {{filename}} && nvim --server "$NVIM" --remote-send ":{{line}}<CR>"'';
    };
  };
  my.nvim.snacks.extraLuaConfig = /*lua*/ ''
    dofile('${./main.lua}')({ extra_config = '${nvimLazygitConfig}' })
  '';
}
