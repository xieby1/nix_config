---
name: home-manager-module
description: Write home-manager modules with options, config, and tests. Use when creating or modifying NixOS/home-manager modules, defining custom options, generating test.nix files, or applying this repo's local-args/global-args, importApply, and colocated npins conventions.
---

# Writing Home-Manager Modules

## File Structure

A single-file module can be `module-name.nix`. When it needs a pin manifest, tests, or another file, use a directory:

```
module-name/
├── default.nix   # Module definition (options + config)
├── sources.json  # Optional pins owned by this module
├── test.nix      # Optional tests using pkgs.lib.runTests
```

## local-args and global-args (Repository Convention)

Separate explicit parent-to-child dependencies from the shared module-evaluation environment.
This uses Nixpkgs' existing `lib.modules.importApply` pattern for lexical dependency injection; `local-args` and `global-args` are repository terminology, not Nix keywords.

- **local-args**: the first argument, supplied explicitly by the importing parent. Use it for composition choices and parent-provided package sets such as `enableExtendedCLI` and `pipkgs`.
- **global-args**: the argument supplied by the module evaluator to the returned module function. It includes normal module arguments such as `lib`, `pkgs`, and `config`, plus custom arguments from `specialArgs` or `_module.args`, such as `iconCatalogs`. Request `_module.args` entries by name in the parameter pattern; `...` alone does not collect them.

```nix
# example/default.nix — the parent lists ./example in imports.
{ ... }: let
  sources = import <npins> {input = ./sources.json;};
in {
  home.file.".config/example".source = sources.example.outPath;
}
```

Only add a local argument header when the parent supplies a dependency.
For example, `lib.modules.importApply ./extensions { inherit enableExtendedCLI pipkgs; }` supplies `{ enableExtendedCLI, pipkgs }:` before the ordinary module arguments.

### Rules

- Keep related pins together beside the module that owns them. For genuinely shared pins, use one manifest at the nearest common owner. Other consumers may read that same file. Do not forward `src` or an entire pin set through dispatchers.
- Forward local arguments explicitly at each required import edge; there is no automatic parent-to-child inheritance.
- Set policy defaults once at the entry point. Children require the arguments forwarded to them rather than silently supplying another default.
- For a new manifest only, run `npins --lock-file ./sources.json init --bare` from the module directory before `add`. This skips the default Nixpkgs pin and leaves `default.nix` alone.
- For one pin, use `npins --lock-file path/to/sources.json update <pin>`. Avoid directory-mode `init`/`upgrade`, which can overwrite `default.nix`.
- For an entire subtree, use `npinsr -d path/to/node show`, `verify`, or `update --dry-run`. Only run `update` without `--dry-run` when the whole subtree is in scope. The standalone wrapper includes the node itself and its descendants; `-d` defaults to `.`.
- Select optional import subtrees with a flag independent of the current configuration, such as the explicitly supplied `enableExtendedCLI`. Do not derive the import list from the current evaluation's `config` or `_module.args`. Local arguments can still hold lazy values; their name describes who supplies them, not when every value is evaluated.
- Keep mergeable, user-overridable settings as module options. Local arguments are dependencies or deliberate composition choices, not a replacement for all options.
- “Global” means within one module evaluation, not across separate evaluations or submodule scopes.
- `importApply` preserves source locations but does not automatically provide path-based deduplication or `disabledModules` identity. Avoid duplicate applications; if identity is needed, choose an explicit key that distinguishes differently parameterized instances.

### Upstream Precedent

- [Nixpkgs `importApply` documentation](https://github.com/NixOS/nixpkgs/blob/master/lib/modules.nix): documents the extra argument followed by a normal module function, including the module-identity caveat.
- [Flake-parts: Define a Module in a Separate File](https://flake.parts/define-module-in-separate-file.html): demonstrates the same two-stage structure and the alternative of exposing configuration through options.
- [Nixpkgs PR #230588](https://github.com/NixOS/nixpkgs/pull/230588): discusses lexical dependency injection versus parameterized module generation, and the trade-off with options. This convention adopts the supported mechanism, not a claim of community-wide agreement on these names or rules.

## Module Template

```nix
{ config, pkgs, lib, ... }:
let
  cfg = config.<optionPath>;
in {
  options.<optionPath> = lib.mkOption {
    type = lib.types.listOf (lib.types.submodule {
      options = {
        myField = lib.mkOption {
          type = lib.types.str;
          description = "...";
        };
        optionalField = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "...";
        };
      };
    });
    default = [];
    description = "...";
  };

  config = lib.mkIf (cfg != []) {
    # Transform cfg into actual home-manager config
  };
}
```

## Test Template

Tests use `nix eval -f test.nix` — success when output is `[ ]` (empty list).

```nix
let
  pkgs = import <nixpkgs> {};
in pkgs.lib.runTests {
  test-name = {
    expr = <expression>;
    expected = <expected value>;
  };
}
```

Run tests with: `nix eval -f test.nix`

## Testing Function-Style Modules

Modules that are functions (not traditional home-manager modules with options/config) can still be tested:

```nix
let
  pkgs = import <nixpkgs> {};
in pkgs.lib.runTests {
  test-module = pkgs.lib.testAllTrue [
    (pkgs.lib.hasInfix "expected-string" content)
    (pkgs.lib.hasInfix "another-string" content)
  ];
  test-assertion = {
    expr = builtins.tryEval (import ./default.nix { invalid-param = true; });
    expected = { success = false; value = false; };
  };
}
```

Where `content` is the output of the function, often obtained via `builtins.readFile`.

## Common Patterns

- Use `pkgs.lib.filterAttrs (_: v: v != null)` to drop unset optional fields before serialization
- Use `pkgs.lib.types.either pkgs.lib.types.str (pkgs.lib.types.listOf pkgs.lib.types.str)` for fields accepting one or many strings
- Use `pkgs.lib.mkIf` to conditionally apply config only when the option is non-empty
- Use `pkgs.lib.testAllTrue` instead of manually comparing attrsets for simple boolean checks
- Use `pkgs.lib.hasInfix` to check if a string contains a substring
- Use `builtins.tryEval` to test code that should fail (e.g., assertion failures)
- Declare variables in the narrowest scope needed — avoid top-level declarations when only used in one test
- Reference example module at `~/.config/nixpkgs/usr/yq-merge/`

## References

- `nixpkgs` or `pkgs` source code: `~/.config/npins/nixpkgs/`
- `lib` source code: `~/.config/npins/nixpkgs/lib/`
- `home-manager` source code: `~/.config/npins/home-manager/`
