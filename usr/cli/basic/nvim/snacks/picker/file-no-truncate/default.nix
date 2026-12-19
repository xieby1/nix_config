{ ... }: {
  nixpkgs.overlays = [(final: prev: {
    vimPlugins = prev.vimPlugins // {
      snacks-nvim = prev.vimPlugins.snacks-nvim.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./main.patch ];
      });
    };
  })];

  my.nvim.snacks.setupArgs.picker.formatters.file = {
    # Paths under the picker cwd are relative, paths under $HOME use ~, and other paths remain absolute.
    # A custom formatter would duplicate Snacks' icons/status/position logic, while a large min_width is only a workaround.
    # The local patch preserves Snacks' path normalization and adds a width-truncation switch to the stock formatter.
    # Tradeoff: long entries can run past the pane and be clipped rather than shown with an ellipsis.
    truncate = false;
  };
}
