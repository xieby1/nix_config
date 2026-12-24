TLDR: Keep `jmfederico/pi-web` (current). Not switching to `agegr/pi-web`: upstream explicitly refuses subpath deployments, has no separate session daemon, bundles an exact-pinned pi SDK instead of our Nix pi, and is incompatible with our `pi-read-aloud` web plugin. Re-verified 2026-12-23 against agegr `main` `c1c21b8` / `v0.24.1`.

# Pi Web UI Comparison

Web/browser UIs for the pi coding agent. Evaluated for *my* setup:

- VPS = Home Manager `targets.genericLinux`, **root systemd user services + linger**
  (`server/default.nix`, `server/caddy`, `server/authelia`).
- Access = **Caddy + Authelia forward_auth** at `xieby1.cn`, **one subpath per app**
  with `uri strip_prefix` (see `/sixu/xby/*`, `/circle/xby/*`, `/web/*`).
- pi is **Nix-pinned** via `pkgs.pkgsu.pi-coding-agent`; sessions symlinked out of
  store to `~/Gist/Data/pi/sessions`. One reproducible agent runtime, please.
- Use from phone/tablet, sessions must not die when the browser goes away.

jmfederico and agegr entries re-verified 2026-12-23: **our installed pi = `1.10.0`** (Nix `pkgsu.pi-coding-agent` with `config.my.pi.overrides`), jmfederico pinned `v1.202612.4` (latest `1.202612.6`), agegr `v0.24.1` / npm `0.24.1` (`main` `c1c21b8`). xing-shuyin figures and Stability stats are the older 2026-09-23 snapshot (npm pi-coding-agent was `0.87.1` then; latest npm is now `1.11.0`).

## At a glance

| | jmfederico/pi-web | xing-shuyin/pi-web-ui | agegr/pi-web |
|---|---|---|---|
| Stars / npm | 803★ / 8.8k mo | 230★ / 27.2k mo | 6707★ / 21.7k mo |
| Runtime | **separate session daemon** + web/API | pi SDK **in-process** | pi SDK **in-process** |
| In-flight turn survives web restart | **yes** | no | no |
| Idle eviction | no | no | **yes, 10 min idle default** (`PI_WEB_IDLE_TIMEOUT_MS`, `0` disables); running/subagent/liveness-registered sessions exempt, idle wrapper restarts from JSONL on next use |
| pi SDK binding | **peer** (`*` on `1.202612.6`; uses your pi, no bundled copy) | bundled `>=0.85.1 <0.87.0` | bundled exact `1.11.0` (8 `@earendil-works/*` deps; pin enforced by `lib/pi-packages.test.mjs`) |
| Uses our Nix pi `1.10.0` (`config.my.pi.overrides`) | **yes** — runs installed pi | no (second bundled SDK) | no (bundled `1.11.0`, ignores ours) |
| Multi-machine fleet | **yes** | no | no |
| Built-in auth | none (proxy only) | token (`PI_WEB_TOKEN`) | password + throttle |
| Subpath / prefix deploy | **fully portable** — relative URLs, one build works at `/` or any prefix, no config | **not prefix-safe** — root-absolute `/assets`,`/favicon.svg`,`/ws`,`/api/file`; needs extra root-path proxy routes | **explicitly unsupported upstream** (#576, #1257 `NOT_PLANNED`): no `basePath` in `next.config.ts`, hard-coded root `/api/*` fetches + `proxy.ts`, PWA `start_url`/`scope: "/"`; maintainer warns nginx strip/rewrite breaks login redirects and SW scope |
| Mobile / PWA | PWA, mobile nav still open | **best**: PWA + SW OS notif + offline | PWA, web push; iOS 16.2 blank page (#753) fixed (`gfm-autolink-email-loader` + transpilePackages) |
| Nix packaging | ours in `./default.nix` (also `ogglord/pi-web-nix`) | `Sion10032/pi-web-ui-nix` (**home-manager module**) | none upstream; npm tarball has prebuilt `.next` (no lockfile, needs `node-pty` build) |

## pi SDK binding — the important axis

`@earendil-works/pi-coding-agent` is one package with both the `pi` CLI and the SDK.

- **jmfederico**: peerDependencies on `@earendil-works/pi-ai`, `pi-agent-core` and
  `pi-coding-agent` (now `*` on latest `1.202612.6`; was `>=0.87.0`), no bundled copy → runs
  **your installed pi** with our Nix patches (`config.my.pi.overrides`). Clean fit with
  `pkgs.pkgsu.pi-coding-agent`; peer `*` means we own SDK version-compat checks on upgrades.
- **xing-shuyin** (2026-09 snapshot): bundled `>=0.85.1 <0.87.0` resolved to `0.86.1` (our pi
  back then), lagging npm `0.87.1` and drifting once pkgsu moved past `0.86.x` (our pi is now
  `1.10.0`). `PI_WEB_SDK=global` / `/api/health` → `piSdkCopies` are the escape hatches.
- **Reality for us**: the old `0.86.1` vs `>=0.87.0` blocker is gone — jmfederico is deployed
  and runs on our Nix pi `1.10.0`. xing-shuyin's bundled range is the one now behind pi `1.x`.
- **agegr**: `dependencies` (not peer) exact-pins all 8 `@earendil-works/*` packages to
  `1.11.0` (`pi-coding-agent`, `pi-ai`, `pi-agent-core`, `pi-tui`, `pi-mcp`, `pi-codemode`,
  `pi-schema`, `pi-telemetry`). `lib/pi-packages.test.mjs` asserts every `@earendil-works/*`
  package is a direct dep at its exact locked version with no nested copies, so overriding to
  our Nix pi is against upstream's tested design. `PI_CODING_AGENT_DIR` only redirects the
  config/session/auth dir; there is no external `pi` binary or SDK path option. Runs npm's
  unpatched `1.11.0` SDK instead of our Nix `1.10.0` build.

Config reuse is **not** blocked by bundling — all three read `~/.pi/agent` (or
`PI_CODING_AGENT_DIR`) and share sessions. Only the *code* version differs.

## jmfederico/pi-web (PI WEB)

- Pros:
  - **Session daemon decoupled from web/API** → phone disconnects and web restarts do
    not interrupt work. The one thing that matters for an always-on VPS.
  - Runs **your pi** (peer dep, no second SDK) with our Nix overrides/patches.
  - Deployed in `./default.nix` as `pi-web-sessiond.service` + `pi-web-web.service` on Nix pi `1.10.0`.
  - **Fleet**: one gateway can proxy projects/sessions/terminals/git from other machines.
  - **Fully prefix-portable (verified in the built client).** `index.html` uses `./assets/*`,
    and the client resolves every API/WS/PWA URL through `resolveAppUrl`/`resolveAppWebSocketUrl`
    (`import.meta.env.BASE_URL` resolved against `document.baseURI`; even a leading `/` is
    rewritten to the *application* root, not the origin root). Docs: "one build works at `/`
    and at canonical trailing-slash prefixes such as `/ai/`" — no rebuild, no config, no
    root-path routes. A prefix deploy is just
    `handle_path /pi/* { import auth; reverse_proxy 127.0.0.1:8504 }`.
  - Authelia covers its missing built-in auth.
- Cons:
  - **No built-in auth at all** (README/FAQ: do not expose to the internet; VPN/tunnel/
    authenticated proxy only). Authelia covers this on our route.
  - **English-only**; feature gaps noted 2026-09 (not all re-checked): no PDF/DOCX/audio preview
    (#119); no ANSI tool output (#121); no chat minimap (#118); no per-message rewind/fork
    (#237, #221); no web push (#193).
  - Auto-installs bundled Pi packages (`pi-session-naming` etc.) into `settings.json` → needs
    our `pi-package-dismissals.json` + `yq` activation cleanup and `test.nix`.
  - `pi-read-aloud` browser plugin uses jmfederico's `piWeb.plugins` host — only works here
    (and under compatible plugin hosts), not under agegr.
  - Session views go blank after a session-daemon restart, no replay (#185).
  - Mobile nav redesign pending (#173); younger project (803★).
  - `ogglord/pi-web-nix` is brand-new/0-star → vendor it, don't trust it blindly.

## xing-shuyin/pi-web-ui

- Pros:
  - **Best browser/mobile client**: installable PWA, service-worker OS notifications that
    fire while backgrounded, offline shell, 10 languages, desktop app.
  - Richest features: subagents + templates, MCP hot-reload, terminal-backed bash, Git
    panel, background-task panel, goal mode, plugins/themes, DSH engine.
  - Built-in token auth + strict Origin/Host check + host allow-list (defense in depth).
  - **Best Nix story**: `Sion10032/pi-web-ui-nix` ships a **home-manager module** + VM test.
  - Very active (daily releases).
- Cons:
  - **Bundled npm SDK** (`0.86.1` at the 2026-09 snapshot; our pi is now `1.10.0`) — a second
    copy we do not control, which drifts from `pkgsu` pi.
  - **In-process runtime**: a server restart loses the in-flight turn (it only reports
    "last run was interrupted" afterward).
  - **Subpath hosting is a first-class weakness (root-absolute paths).** The built
    `web/dist` keeps root-absolute refs the app cannot re-base: `index.html` → `/assets/*`,
    `/favicon.svg`; KaTeX CSS → `url(/assets/…)`; JS → `/icons/icon-192.png`. Upstream's own
    `deploy/nginx-subpath.conf` therefore proxies `/pi/` **plus** root `/assets/`,
    `/favicon.svg`, `/api/file`, `/api/health`, `/ws` — it works *only* if pi-web-ui owns
    those origin-root paths. There is **no configurable base path** (`subpath`, `basePath`,
    `BASE_URL`, `proxy_pass`, `strip_prefix` all return 0 hits across upstream issues+PRs;
    the README documents the nginx recipe instead of tracking it as a bug). Consequence: on a
    shared host the root `/api/*` route collides with anything else owning it (e.g. Authelia)
    → use a dedicated hostname. Also needs `Host` forwarded as the full authority incl. port
    (strict Origin≡Host, from #3) or WS upgrades 403.
  - Newest (2026-08); one merge/release owner (code contributions are multi-person).
    Its **0 open issues is a triage artifact**, not stability: 137 filed in 7 weeks, median
    4.1 h to close (see Stability).
  - node-pty native module → build script must be allowed in the derivation.

## agegr/pi-web

Re-checked 2026-12-23 against `main` `c1c21b8` (2026-12-23, 12 commits past `v0.24.1`, released 2026-12-22; npm latest `0.24.1`).

- Pros:
  - Biggest community and most polished *local* client: session branching / "Edit from here" /
    fork, file preview (PDF/DOCX/audio/images), minimap, ANSI, Mermaid, git diff panel, worktree
    switching, provider usage, web push, i18n (English, zh-CN, zh-TW, ko, ru, ar).
  - Built-in password auth + global throttle (`PI_WEB_PASSWORD`), Host allow-list
    (`PI_WEB_ALLOWED_HOSTS`), iframe allow-list (`PI_WEB_FRAME_ANCESTORS`); shared config and
    session files under `~/.pi/agent` (`PI_CODING_AGENT_DIR`).
  - Ships prebuilt `.next` in the npm tarball, so packaging doesn't have to run `next build`.
- Cons (all verified in source on `c1c21b8`):
  - **Subpath explicitly rejected upstream** (#370, #576 closed 2026-09-10; #1257 closed
    `NOT_PLANNED` 2026-10-15). `next.config.ts` has no `basePath` (`PAGES_BASE_PATH` in `demo/`
    is only the frozen GitHub Pages demo); client code still has root-absolute `fetch("/api…")`
    / `EventSource` URLs (`hooks/useAgentSession.ts` etc.), `proxy.ts` matches `/api` at root,
    and `app/manifest.webmanifest/route.ts` sets `start_url: "/"`, `scope: "/"`. Maintainer
    warns nginx strip/rewrite makes login bounce to domain root and lets the service worker
    take over the whole origin. Breaks `https://xieby1.cn/pi/dell/` in
    `usr/cli/server/caddy/pi-web/caddy.nix` (`uri strip_prefix /pi/dell`); requires a dedicated
    subdomain/hostname (DNS + TLS + Authelia rule + `PI_WEB_ALLOWED_HOSTS`), separate port, or
    tailnet-only address.
  - **No session daemon — in-process runtime in a single Next.js process.** `bin/pi-web.js`
    spawns one `next` child; `lib/server-process.ts` ties the Next server lifetime to the
    launcher via IPC (`exitWithLauncher`). `lib/rpc-manager.ts` calls
    `createAgentSessionServices` / `createAgentSessionFromServices` in-process. Restarting
    the service (pin bump, `home-manager switch` store-path change, OOM) interrupts live runs
    and marks orphaned runs `interrupted`.
  - **Idle session eviction after 10 min by default** (`PI_WEB_IDLE_TIMEOUT_MS`, `0` disables;
    `lib/agent-session-wrapper.ts`). Timer only fires on truly idle sessions — running turns,
    live subagents and extensions with a session-liveness registration
    (`@agegr/pi-web/session-liveness/v1` in `docs/integrations.md`) are exempt — so it drops
    idle wrappers' in-memory extension state and restarts them from JSONL on next use
    (`docs/extensions.md`), rather than killing active turns. Server restart remains fatal.
  - **Bundled exact SDK `1.11.0`, not our Nix pi**: second unpatched runtime that ignores
    `config.my.pi.overrides`, test-enforced (`lib/pi-packages.test.mjs`), no external pi option.
  - **`pi-read-aloud` web UI breaks**: agegr's extension web UI is ADR 0008's `pi-web/v1/claim-ui`
    event-bus web cards (`docs/integrations.md`), not jmfederico's `piWeb.plugins` package
    manifest (`browserRoot` / `web/browser.mjs` + `web/server.mjs` in
    `~/.local/state/pi-web/plugins/pi-read-aloud`). Browser read-aloud would have to be ported;
    terminal Alt+R (`pi` extension) is unaffected.
  - **Declarative config conflicts**: Settings / Plugins / Skills / MCP UIs write `models.json`,
    `settings.json` (incl. `packages` and skills frontmatter) and `mcp.json`, fighting our
    `yq-merge` management and store-symlinked extensions.
  - **Nix packaging cost**: npm tarball lacks `package-lock.json` (use the git tag's lockfile for
    `buildNpmPackage`); `node-pty` native module needs build scripts/toolchain enabled
    (`postinstall` `bin/prepare-terminal.js` is only a macOS chmod, fine on Linux); Node
    `>=22.19.0` required (our `pkgs.nodejs_22` `22.23.5` is fine). Plus local patches to keep
    `demo/`-free root paths working — better to serve it only at origin root on its own host.
  - Old issues no longer cited as current blockers: iOS 16.2 blank page (#753) is fixed
    (`lib/gfm-autolink-email-loader.cjs` in `next.config.ts`); #923 memory growth / #924 mobile
    battery were from the 2026-09 snapshot and were not re-measured.

## Reuse of `~/.pi/agent`

Both finalists default `--agent-dir` / `PI_CODING_AGENT_DIR` to `~/.pi/agent`, so both read
our settings, models, auth, extensions, skills, sessions, packages, and MCP — but it is not
pure reuse:

| `~/.pi/agent/*` | jmfederico | xing-shuyin |
|---|---|---|
| `settings.json` | ✅ agent state | ✅ read + its own Settings UI |
| `models.json`, `auth.json` | ✅ | ✅ |
| `extensions/` (our 7) | ✅ "globally installed Pi extensions" | ✅ per-extension switches |
| skills | ✅ | ✅ |
| `sessions/` | ✅ | ✅ `<agentDir>/sessions/--<cwd>--/` |
| `npm/` pi packages | ✅ | ✅ reads `<agentDir>/npm/package.json` |
| `trust.json` | ✅ explicit; no browser trust prompt | reads agent dir; undocumented |
| `mcp.json` (`ddgs`) | via our `pi-mcp-adapter` | via our extension **+ its own `~/.pi-web/mcp.json`** |
| injects own pi extension | ✅ `extensions/pi-web.ts` + packages | ✅ `extensions/webui.ts` |
| own UI state dir | `~/.config/pi-web/` | `~/.pi-web/` |

Caveats:
- **SDK source differs** (above): jmfederico runs our Nix pi; agegr and xing-shuyin run their own bundled npm SDK.
- **Both inject their own extension** → ours *plus* theirs, not pure reuse.
- **xing-shuyin adds a second MCP surface** (`~/.pi-web/mcp.json`) beside our extension.
- **Declarative conflict**: our `settings.json`/`models.json` are yq-merge-managed and our
  `extensions/` are read-only store symlinks; both UIs' Settings panels write those files,
  so treat them read-only or fold changes back into yq-merge. xing-shuyin also writes
  `provider-keys.json` into the agent dir.
- **TUI-only extensions** (`titlebar-spinner.ts`, `pi-heuristic-notify.ts`) likely no-op or
  warn under a headless web runtime.
- **npm update flows** (`pi install`, `npm i -g`) do not fit our Nix model — disable them.

## Stability

| | xing-shuyin | jmfederico |
|---|---|---|
| Age | 7 weeks | 4.5 months |
| Issues filed / open | 137 / **0** | 104 / **38** (~5 bugs, rest features) |
| Median time-to-close | **4.1 h** | 67.8 h |
| Closed ≤24 h | **93%** | 33% |
| p90 time-to-close | 19 h | **≈37 days** |
| Commits, last 30 d | **653** | 191 |
| Releases, last 30 d | **57 (~2/day)** | 3 (monthly) |
| Bug reports / month | **~19** | ~2.7 |

xing-shuyin is **responsive but volatile** — a rolling release at ~7× the bug-discovery rate;
its 0-open board is a triage artifact (median 4.1 h), not an absence of defects (the closed
set includes data loss #280 and a compaction desync #276). jmfederico is **conservative but
slow** — monthly releases and fewer bugs, but a 37-day p90 lets real bugs (#185) linger. For
a 24/7 box we leave alone, lower churn wins.

## Verdict

**Decision (2026-12-23): stay on `jmfederico/pi-web`; do not switch to `agegr/pi-web`.**
agegr's client UX (zh-CN UI, fork/branching, PDF/DOCX preview, git panel, web push) is attractive,
but re-checking latest source confirmed the architectural disadvantages for *this* setup are
still intact:

1. **Subpath at `xieby1.cn/pi/dell/` keeps working with Authelia and no root-path collisions.**
   agegr refuses subpath support upstream (reaffirmed in #1257 after #576) and warns its own
   root-absolute API, login and service-worker paths break under prefix proxies. Switching
   means giving up the shared subpath route for a dedicated hostname/port.
2. **Session daemon keeps runs alive across web restarts and deploys.** jmfederico's
   `pi-web-sessiond` owns runtimes independently of `pi-web-web`; agegr's single Next.js
   process runs pi in-process and is explicitly tied to its launcher lifetime, so upgrades
   and `home-manager switch` restarts interrupt live turns.
3. **Runs our Nix-pinned, Nix-patched pi** (peer dep, currently pi `1.10.0` with
   `config.my.pi.overrides`) instead of agegr's test-enforced exact `1.11.0` npm SDK.
4. **Keeps `pi-read-aloud` in the browser** via jmfederico's `piWeb.plugins` host.
5. **Authelia covers jmfederico's missing built-in auth**, and lower churn suits an
   always-on box (Stability stats are from 2026-09).

Accepted trade-offs of staying on jmfederico: English-only UI, fewer client features
(preview/fork/push gaps listed above), `pi-package-dismissals.json` + `yq` cleanup for its
auto-installed packages, session views blanking after a sessiond restart (#185), slower
bug closure. Also on agegr, idle eviction itself is milder than first assumed (only idle
sessions sleep, and `PI_WEB_IDLE_TIMEOUT_MS=0` disables it) — the blockers are subpath,
restart survival, bundled SDK and plugin incompatibility.

**Switch to `xing-shuyin/pi-web-ui`** only if mobile PWA/notifications/subagent features
outweigh bundled SDK, in-process runtime and subpath friction.

## Current integration (jmfederico, already deployed)

- Pinned with npins in `./sources.json` (`jmfederico/pi-web` `v1.202612.4`), packaged from
  release source `dist/` via `buildNpmPackage` in `./default.nix` (node `pkgs.nodejs_22`).
- Two `systemd.user.services`: `pi-web-sessiond.service` (`bin/pi-web-sessiond`) and
  `pi-web-web.service` (`bin/pi-web-server`), `PI_WEB_DATA_DIR=~/.local/state/pi-web`,
  `PI_WEB_PORT` from `./port.nix` (`8504`); units inherit manager PATH so terminal/bash find
  our Nix `pi`. Units are declarative — never run `pi-web install`.
- Auto-install of jmfederico's bundled packages is suppressed via
  `pi-package-dismissals.json` plus an idempotent `yq` activation cleanup of
  `@jmfederico/pi-session-naming` in `~/.pi/agent/settings.json` (tested in `./test.nix`).
- Caddy on aliyun (`usr/cli/server/caddy/pi-web/`): `handle /pi/dell/*` with `import auth`
  (Authelia), `uri strip_prefix /pi/dell`, `reverse_proxy` to local bridge port `9008`;
  `pi-web-bridge-dell.service` (`socat`) forwards that loopback port over aliyun's userspace
  Tailscale SOCKS5 proxy to dell's `8504`. Only the `/pi/dell/` prefix is routed; jmfederico
  keeps its relative asset/API/WS/PWA URLs under `/pi/dell/` itself.

## Also considered

- `ygncode/pi-web` — Go server, PWA-first, Tailscale-native, mobile-optimised; beta,
  thinner adoption (711 mo). Best if mobile UX > maturity.
- `thecodacus/pithagoras` — server-owned runs, append-only event log replays missed
  events, built-in `PORTAL_PASSWORD`, channels (Discord/Telegram); Docker. Pick if you
  want built-in auth without a VPN.
- `rcarmo/piclaw` — self-hosted "AI workspace", Docker/portable, scheduled tasks, i18n.
- `BlackBeltTechnology/pi-agent-dashboard` — "army of agents": parallel sessions,
  OpenSpec, zrok tunnel.
- `Epsilondelta-ai/pi-web` — single Go binary + trusted plugin catalog.
- `isr4el-silv4/pi-web-ui` — *not* a session UI: Chrome side-panel + CDP bridge to give
  the agent browser control.
- Forks/derivatives of agegr: `@pricening/pi-web`, `@silgrid/pi-web`, `@rainmanhhh/pi-web`,
  `@baique/pi-web-sky`, `@realchendahuang/dahuang-pi-web-ui`, `@twofive/snail-pi-web`,
  `@timmygod/pi-web-local` (= ygncode fork tuned for local LLMs).
- Shared gaps of all: no multi-user/RBAC, no sandbox (agent has the VPS shell), no
  native mobile app, no GitHub/PR integration, no cron/scheduled runs.
