{ ... }: {
  # Include session-file size (S5.5M) in Pi's built-in footer stats line.
  my.pi.overrides = [
    (pkg: pkg.overrideAttrs (old: {
      patches = (old.patches or []) ++ [ ./main.patch ];
    }))
  ];
}
