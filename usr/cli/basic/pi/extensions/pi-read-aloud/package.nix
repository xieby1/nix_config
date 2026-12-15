{ pkgs ? import <nixpkgs> {} }:
pkgs.buildNpmPackage {
  pname = "pi-read-aloud";
  version = "0.1.0";
  src = ./.;
  npmDepsHash = "sha256-rhORg5P6ci82QRAHWSQoDq2LFYwhPZd/AZrXuHGqDnc=";
  npmFlags = [ "--ignore-scripts" ];
  dontNpmBuild = true;
  nativeBuildInputs = [ pkgs.autoPatchelfHook ];
  buildInputs = [ pkgs.stdenv.cc.cc.lib ];
}
