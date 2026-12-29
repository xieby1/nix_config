{ pkgs, ... }: {
  my.configFile.".pi/agent/hermes-memory-config.json" = {
    format = pkgs.formats.json {};
    # Bound the session-search DB: prune indexed sessions untouched for 90 days on
    # startup. Rows only -- the JSONL transcripts on disk are never deleted.
    settings.sessionRetentionDays = 90;
  };
}
