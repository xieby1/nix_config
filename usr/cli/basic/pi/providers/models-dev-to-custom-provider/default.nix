provider: let
  apiByNpm = {
    "@ai-sdk/anthropic" = "anthropic-messages";
    "@ai-sdk/openai" = "openai-responses";
    "@ai-sdk/openai-compatible" = "openai-completions";
  };
in {
  yq-merge.".pi/agent/models.json" = {
    generator = builtins.toJSON;
    expr.providers.${provider.id} = {
      baseUrl = provider.api;
      api = apiByNpm.${provider.npm};
      apiKey = provider.api_key;
      models = map (model: {
        inherit (model) id name reasoning;
        input = ["text"] ++ (if builtins.elem "image" model.modalities.input then ["image"] else []);
        cost = let c = model.cost or {}; in {
          input = c.input or 0;
          output = c.output or 0;
          cacheRead = c.cache_read or 0;
          cacheWrite = c.cache_write or 0;
        };
        contextWindow = model.workingContext;
        maxTokens = model.limit.output;
      }) (builtins.filter (model: (model.type or "chat") == "chat") (builtins.attrValues provider.models));
    };
  };
}
