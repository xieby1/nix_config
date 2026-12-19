# Run with nix-instantiate --eval --strict --read-write-mode usr/ai/test.nix.
let
  pkgs = import <nixpkgs> {};
  inherit (pkgs) lib;
  ai = (import ./. { inherit pkgs lib; })._module.args.ai;
  raw = {
    example.models.large.limit = { context = 1050000; input = 922000; output = 128000; };
    other.models = {
      capped.limit = { context = 100000; input = 10000; output = 1000; };
      no-input.limit = { context = 100000; output = 1000; };
    };
  };
  api = (import ./. {
    inherit lib;
    pkgs.callPackage = _: _: builtins.toFile "models-dev-api-test.json" (builtins.toJSON raw);
  })._module.args.ai.models-dev-providers;
in lib.debug.throwTestFailures { failures = lib.runTests {
  test-selected-models = {
    expr = lib.all (provider: lib.all (model:
      model == provider.models.${model.id} && (model.status or null) != "deprecated"
    ) [ provider.large provider.small ]) (
      (with ai.models-dev-providers; [ openai deepseek moonshotai-cn minimax-cn kimi-code-plan-cn ])
      ++ (with ai; [ deepseek moonshot-cn minimax-cn jw2-sub2api-pi-codex jw2-deepseek jw2-kimi jw2-minimax acc-gpt ])
    );
    expected = true;
  };
  test-working-contexts-across-providers = {
    expr = builtins.mapAttrs (_: provider:
      builtins.mapAttrs (_: model: model.workingContext) provider.models
    ) api;
    expected = {
      example.large = 350000;
      other = { capped = 10000; no-input = 33333; };
    };
  };
  test-preserve-upstream-metadata = {
    expr = builtins.mapAttrs (_: provider: provider // {
      models = builtins.mapAttrs (_: model: builtins.removeAttrs model [ "workingContext" ]) provider.models;
    }) api;
    expected = raw;
  };
}; }
