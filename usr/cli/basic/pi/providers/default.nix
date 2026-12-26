{ ai, config, ... }: {
  imports = [
    (import ./models-dev-to-custom-provider ai.jw2-kimi)
    (import ./models-dev-to-custom-provider ai.jw2-minimax)
    (import ./models-dev-to-custom-provider ai.moonshot-cn)
    (import ./models-dev-to-custom-provider ai.minimax-cn)
    # allrouter.cc rejects Pi's session_id header (HTTP 400); keep x-client-request-id.
    {yq-merge.".pi/agent/models.json".expr.providers.acc-openai.compat.sessionAffinityFormat = "openai-nosession";}
    (import ./models-dev-to-custom-provider ai.acc-gpt)
    (import ./models-dev-to-custom-provider ai.acc-gemini)

    # jw-deepseek proxy rejects 'developer' role (only accepts system/user/assistant/tool).
    # Setting supportsDeveloperRole=false makes pi send the system prompt as 'system' instead.
    {yq-merge.".pi/agent/models.json".expr.providers.jw2-deepseek.compat.supportsDeveloperRole = false;}
    (import ./models-dev-to-custom-provider ai.jw2-deepseek)
  ];
  yq-merge.".pi/agent/auth.json" = {
    generator = builtins.toJSON;
    expr = {
      deepseek = {type="api_key"; key=ai.deepseek.api_key;};
    };
  };
  home.file = {
    ".pi/agent/extensions/jw2-sub2api-pi-codex".source =
      if builtins.pathExists ~/Gist/Vault/AI/jw2/sub2api-pi-codex then
        config.lib.file.mkOutOfStoreSymlink ~/Gist/Vault/AI/jw2/sub2api-pi-codex
      else null;
  };
}
