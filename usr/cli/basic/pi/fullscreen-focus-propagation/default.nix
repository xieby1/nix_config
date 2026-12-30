{ ... }: {
  # Let extensions observe fullscreen terminal focus reports without forwarding them to components.
  # Analogous upstream listener-order bug: https://github.com/earendil-works/pi/issues/10405.
  # Closed as not planned without a rationale, hence this local focus-propagation patch.
  my.pi.overrides = [
    (pkg: pkg.overrideAttrs (old: {
      patches = (old.patches or []) ++ [ ./main.patch ];
    }))
  ];
}
