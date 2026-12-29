{ pkgs, lib, ... }: let
  sources = import <npins> {input = ./sources.json;};
  limitMultiplier = 4;
  chunkMultiplier = 2;
  timeoutMultiplier = 4;
  # Load the pinned defaults without reading the user's overrides.
  defaults = lib.importJSON (pkgs.runCommand "pi-hermes-memory-defaults.json" {} ''
    ${lib.getExe pkgs.nodejs} --input-type=module > "$out" <<'JS'
    import { loadConfig } from '${sources.pi-hermes-memory}/src/config.ts';
    console.log(JSON.stringify(loadConfig('./no-config.json')));
    JS
  '');
in {
  # Bound the session-search DB: prune indexed sessions untouched for 90 days on
  # startup. Rows only -- the JSONL transcripts on disk are never deleted.
  my.configFile.".pi/agent/hermes-memory-config.json" = {
    mode = "merge";
    format = pkgs.formats.json {};
    settings.sessionRetentionDays = 90;
    # Bounded rounds; the single-shot run kept hitting the 180s default on the
    # oversized stores. Without this, consolidation is one whole-store call.
    settings.consolidationChunking = true;
    settings.consolidationTimeoutMs = defaults.consolidationTimeoutMs * timeoutMultiplier; # Shared across all rounds.
    settings.consolidationChunkChars = defaults.consolidationChunkChars * chunkMultiplier;
    settings.memoryCharLimit = defaults.memoryCharLimit * limitMultiplier;
    settings.userCharLimit = defaults.userCharLimit * limitMultiplier;
    settings.projectCharLimit = defaults.projectCharLimit * limitMultiplier;
  };
}
