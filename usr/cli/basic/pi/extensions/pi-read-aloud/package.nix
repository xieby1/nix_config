{ pkgs ? import <nixpkgs> {} }:
pkgs.buildNpmPackage {
  pname = "pi-read-aloud";
  version = "0.1.0";
  src = ./.;
  npmDepsHash = "sha256-CKD4K3vfUNG8SEnVdbBPfIzURtatr0tOccxxeTOHvu0=";
  npmFlags = [ "--ignore-scripts" ];
  dontNpmBuild = true;
  nativeBuildInputs = [ pkgs.autoPatchelfHook ];
  buildInputs = [ pkgs.stdenv.cc.cc.lib ];
}
