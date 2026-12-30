{ ... }: {
  my.pi.overrides = [
    (pkg: pkg.overrideAttrs (old: {
      patches = (old.patches or []) ++ [ ./main.patch ];
    }))
  ];
}
