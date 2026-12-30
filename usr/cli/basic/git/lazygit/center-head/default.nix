{ ... }: {
  # With all branches visible, HEAD can fall outside the first 300 commits.
  # On startup and checkout, load more history if needed and center HEAD in the Commits panel.
  # Re-center when the panel expands, but keep the user's selection on ordinary refreshes.
  nixpkgs.overlays = [
    (self: super: {
      lazygit = super.lazygit.overrideAttrs (old: {
        patches = (old.patches or []) ++ [ ./main.patch ];
        nativeCheckInputs = (old.nativeCheckInputs or []) ++ [ self.git ];
        postCheck = (old.postCheck or "") + "\n" + ''
          go test pkg/integration/clients/*.go -run 'TestIntegration/ui/center_head$'
        '';
      });
    })
  ];
  programs.lazygit.settings.git.log.showWholeGraph = true;
}
