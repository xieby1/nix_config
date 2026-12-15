{ ... }: {
  # Share gateway error classification between the native CLI and SDK retry paths.
  my.pi.overrides = [
    (pkg: pkg.overrideAttrs (old: {
      patches = (old.patches or []) ++ [ ./main.patch ];
    }))
  ];
}
