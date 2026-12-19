{ ... }: {
  nixpkgs.overlays = [
    (self: super: {
      niri = super.niri.overrideAttrs (old: {
        patches = (old.patches or []) ++ [
          # Fix DingTalk screen sharing over PipeWire SHM.
          # https://github.com/niri-wm/niri/pull/1791
          ./main.patch
        ];
      });
    })
  ];
}
