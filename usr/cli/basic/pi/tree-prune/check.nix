{ pkgs ? import <nixpkgs> {} }:
let
  sources = import <npins> { input = ../sources.json; };
  pipkgs = import ../pkgs.nix { src = sources.nixpkgs; };
  cli = (pkgs.lib.evalModules {
    specialArgs = { inherit pkgs; };
    modules = [
      (pkgs.lib.modules.importApply ../. { enableExtendedCLI = false; })
      # Only evaluate my.pi; Home Manager options are not declared here.
      { _module.check = false; }
    ];
  }).config.my.pi.finalPackage;
in pkgs.runCommand "pi-tree-prune-check" {
  nativeBuildInputs = [ pipkgs.nodejs ];
  PI_ROOT = "${cli}/lib/node_modules/pi-monorepo";
} ''
  export HOME=$TMPDIR/home
  mkdir -p "$HOME" "$out"
  node --test ${./test.mjs} > "$out/prune.log" 2>&1 || { cat "$out/prune.log"; exit 1; }
  grep -rq 'app.tree.pruneOthers' "$PI_ROOT/dist/bundle"
''
