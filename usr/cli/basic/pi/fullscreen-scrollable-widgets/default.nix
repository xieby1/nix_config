{ ... }: {
  # Let extension widgets scroll with the fullscreen transcript instead of pinning them to the input dock.
  my.pi.overrides = [
    (pkg: pkg.overrideAttrs (old: {
      patches = (old.patches or []) ++ [ ./main.patch ];
    }))
  ];
}
