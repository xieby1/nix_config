{ ... }: {
  nixpkgs.overlays = [(final: prev: {
    lazygit = prev.lazygit.overrideAttrs (old: {
      patches = (old.patches or []) ++ [ ./main.patch ];
      nativeCheckInputs = (old.nativeCheckInputs or []) ++ [ final.git final.python3 ];
      postCheck = (old.postCheck or "") + "\n" + ''
        go build -o commits-test-bin .
        python3 ${./test.py} ./commits-test-bin
        rm commits-test-bin
      '';
    });
  })];
}
