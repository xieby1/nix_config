{ ... }: {
  nixpkgs.overlays = [(final: prev: {
    vimPlugins = prev.vimPlugins // {
      snacks-nvim = prev.vimPlugins.snacks-nvim.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./main.patch ];
      });
    };
  })];

  my.nvim.snacks.setupArgs.picker.formatters.file = {
    # Keep complete paths in the list instead of abbreviating them for the pane width.
    # A custom formatter would duplicate Snacks' icons/status/position logic, while a large min_width is only a workaround.
    # The local patch adds this option to the stock formatter instead.
    # Tradeoff: long entries can run past the pane and be clipped rather than shown with an ellipsis.
    truncate = false;
  };
}
