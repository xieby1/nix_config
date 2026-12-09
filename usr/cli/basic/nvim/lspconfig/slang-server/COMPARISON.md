# Verilog and SystemVerilog language server comparison

This configuration uses `slang_server` for navigating elaborated RTL.

Maintenance notes are current as of December 2026.

- `slang_server`
  - Pros
    - Supports completion, go-to-definition, and find references.
    - Shows widths and parameter values for the selected instance.
  - Maintenance — v0.3.1 was released in October 2026, with further feature work in December.
- `verible`
  - Pros
    - Formats code, offers lint fixes, and supports go-to-definition.
  - Cons
    - Lacks completion. Cross-file navigation requires a filelist.
  - Maintenance — the formatter and linter received updates in November 2026.
- `veridian`
  - Pros
    - Supports completion and go-to-definition. Integrates with Verible, Verilator, and Slang.
  - Cons
    - Go-to-definition missed the `bind` target in test.
  - Maintenance — the last commit was in November 2025.
- `svlangserver`
  - Pros
    - Supports completion and go-to-definition, including jumps to port definitions.
    - Reports module hierarchy and supports linting with Icarus or Verilator.
  - Maintenance — the latest npm release was in May 2022 and the last commit was in November 2025.
- `svls`
  - Pros
    - Reports diagnostics using the project's `svlint` rules.
  - Cons
    - Lacks completion and go-to-definition.
  - Maintenance — v0.2.14 was released in November 2025, with dependency updates in November 2026.
- `hdl_checker`
  - Pros
    - Handles mixed VHDL/Verilog dependencies and reports ModelSim diagnostics.
  - Cons
    - Lacks completion. Go-to-definition works only for known dependencies.
  - Maintenance — v0.7.5 was released in September 2026. The previous release was in 2021.
