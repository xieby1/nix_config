{ pkgs, lib, ... }: let
  models-dev-api_json = pkgs.callPackage ./models-dev-api {};
  models-dev-providers = withModelSelections (
    withWorkingContext (builtins.fromJSON (builtins.readFile models-dev-api_json))
  );
  # Conservative Pi budget, not the advertised limit or a measured effective length.
  withWorkingContext = builtins.mapAttrs (_: provider: provider // {
    models = builtins.mapAttrs (_: model: model // {
      workingContext = lib.min
        (model.limit.input or model.limit.context)
        (builtins.div model.limit.context 3);
    }) provider.models;
  });
  modelSelections = {
    openai = {
      large = "gpt-6.3-astra";
      small = "gpt-6-luna";
    };
    deepseek = {
      large = "deepseek-flash";
      small = "deepseek-flash";
    };
    minimax-cn = {
      large = "MiniMax-M4";
      small = "MiniMax-M3.1-Flash";
    };
    moonshotai-cn = {
      large = "kimi-k3.2-flash";
      small = "kimi-k3.2-flash";
    };
    kimi-code-plan-cn = {
      large = "k3.2-flash";
      small = "k3.2-flash";
    };
    google = {
      large = "gemini-4-neon";
      small = "gemini-4-argon";
    };
  };
  withModelSelections = builtins.mapAttrs (id: provider:
    provider // builtins.mapAttrs (_: modelId: provider.models.${modelId}) (modelSelections.${id} or {})
  );
in {
  cachix_packages = [
    models-dev-api_json
  ];
  _module.args.ai = rec {
    inherit models-dev-providers;
    default_small = rec {
      provider = jw2-deepseek;
      model = provider.small;
    };
    default_large = rec {
      provider = jw2-kimi;
      model = provider.large;
    };
    deepseek = models-dev-providers.deepseek // {
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/deepseek_api_key_nvim.txt);
    };
    moonshot-cn = models-dev-providers.moonshotai-cn // {
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/moonshot-cn.txt);
    };
    minimax-cn = models-dev-providers.minimax-cn // {
      # Pi appends /v1/messages for anthropic-messages; models.dev's AI-SDK URL already ends in /v1.
      api = lib.removeSuffix "/v1" models-dev-providers.minimax-cn.api;
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/minimax-cn.txt);
    };
    tavily.api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/tavily.txt);
    jw2-sub2api-pi-codex = models-dev-providers.openai // {
      id = "jw2-sub2api-pi-codex";
      name = "JW2 sub2api-pi-codex";
    };
    jw2-deepseek = models-dev-providers.deepseek // {
      id = "jw2-deepseek";
      name = "JW2 DeepSeek";
      api = lib.trim (builtins.readFile ~/Gist/Vault/AI/jw2-url.txt) + "/v1";
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/jw2-deepseek.txt);
    };
    jw2-kimi = models-dev-providers.kimi-code-plan-cn // {
      id = "jw2-kimi";
      name = "JW2 Kimi";
      api = lib.trim (builtins.readFile ~/Gist/Vault/AI/jw2-url.txt);
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/jw2-kimi.txt);
    };
    jw2-minimax = models-dev-providers.minimax-cn // {
      id = "jw2-minimax";
      name = "JW2 MiniMax";
      api = lib.trim (builtins.readFile ~/Gist/Vault/AI/jw2-url.txt);
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/jw2/minimax.txt);
    };
    acc-gpt = models-dev-providers.openai // {
      id = "acc-openai";
      name = "ACC OpenAI";
      api = lib.trim (builtins.readFile ~/Gist/Vault/AI/aacc/url.txt);
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/aacc/gpt.txt);
    };
    acc-gemini = models-dev-providers.google // {
      id = "acc-gemini";
      name = "ACC Gemini";
      api = lib.trim (builtins.readFile ~/Gist/Vault/AI/aacc/url.txt);
      api_key = lib.trim (builtins.readFile ~/Gist/Vault/AI/aacc/gemini.txt);
      npm = "@ai-sdk/openai";
    };
  };
}
