# Directory-deployed web applications

**Proposal, not the current deployment.**
See [TODO.md](./TODO.md) for the rollout and acceptance checks.

Deploy a trusted application by publishing one directory.
Caddy serves its static files immediately, and the first API request starts its server.
A burst of requests shares one process; after an idle period the process exits, but its socket stays available.
Adding an app requires no port assignment, Caddy reload or per-app unit file.

## Where this fits

Today [Caddy](./caddy/default.nix) serves `~/web` at `/web/` behind [Authelia](./authelia/default.nix) and proxies individual services to configured upstreams.
Keep `/web/` for static sites and introduce `/apps/` alongside it.
Only the new app traffic uses Unix sockets initially; Authelia and existing services can keep using loopback TCP.

```text
Browser → HTTPS → Caddy → Authelia checks the original URL
                    │     on success:
                    ├─ /web/…                 → existing ~/web/…
                    ├─ /apps/notes/…          → notes/public/…
                    └─ /apps/notes/api/…      → HTTP over notes.sock
                                                       │
                                      app@notes.socket │ owns the listener
                                                       ▼
                                      app@notes.service → notes/server/main
```

## What to deploy

```text
/srv/apps/notes/                     # trusted, read-only release
├── public/
│   ├── index.html
│   └── app.js
└── server/
    └── main                         # executable HTTP server

$XDG_STATE_HOME/apps/notes/          # writable state, outside the release
└── notes.db                         # optional, e.g. SQLite
$XDG_RUNTIME_DIR/apps/notes.sock     # ephemeral, owned by systemd
```

`public/` and `server/` are fixed deployment boundaries, even when each contains only one file.
Caddy serves only `public/`; systemd runs `server/main` directly from `server/`.
There is no fallback to a top-level executable named `server`.

```ini
# app@.service
[Service]
WorkingDirectory=/srv/apps/%i/server
ExecStart=/srv/apps/%i/server/main
StateDirectory=apps/%i
```

The state and runtime directories belong to the app account.
Systemd creates the state directory and passes its absolute path in `STATE_DIRECTORY`.
Ship a self-contained executable or arrange its interpreter and dependencies before publishing.
Restarting or replacing a release must not reset durable state.

## How Caddy selects an app

Caddy does not enumerate directories or ask systemd which apps are running.
It derives the destination from a single validated URL segment shared with discovery, for example `notes` matching `[a-z0-9][a-z0-9-]{0,47}`.

1. Reserve `/apps/` before the portal fallback.
   Reject ambiguous paths, including encoded separators and traversal, before deriving a filesystem or socket path.
2. Remove client-supplied `Remote-*` identity headers and authorize the original URL before rewriting it, following the [XingYao route](./caddy/xingyao/caddy.nix).
   The current default for this namespace is admin-only two-factor access.
3. Redirect `/apps/notes` to `/apps/notes/` so relative links work.
   Match `api` as a complete segment before static files.
   Forward `/apps/notes/api` as `/` and `/apps/notes/api/items?q=a` as `/items?q=a`, preserving method, body and query.
4. Serve everything else relative to `/srv/apps/notes/public/` with no directory listing.
   An API failure must never fall through to a static file or the login portal.
   A missing or unavailable socket can produce `502`; a missing static file returns `404`.

For a named Caddy regexp `app`, capture 1 supplies `{re.app.1}`.
For example, with app account UID 1234, `unix//run/user/1234/apps/{re.app.1}.sock` resolves to `unix//run/user/1234/apps/notes.sock`.
Generate the runtime prefix once for the **app account**, not Caddy's UID.
`%t` is a systemd specifier, not a Caddy placeholder.
Verify the packaged Caddy with two different apps before relying on dynamic upstream selection.

## Who owns the listener

- **`app@.socket`** uses `ListenStream=%t/apps/%i.sock` and `Accept=no`.
  Starting `app@notes.socket` creates the listener, not an application process.
- **`app@.service`** starts the matching `server/main` when a connection arrives.
  The kernel queues the connection while the process starts.
  The server validates `LISTEN_PID` and `LISTEN_FDS` and adopts the single listening descriptor (fd 3) using the [systemd activation protocol](https://www.freedesktop.org/software/systemd/man/latest/sd_listen_fds.html).
  It must not bind, unlink or shut down the shared listener.
- **The application** handles HTTP and owns the idle policy.
  Start with 60 seconds after the last active request finishes; never expire an active stream or upgraded connection.
  On idle, stop accepting, close idle client connections and exit successfully without an unconditional restart.
  Coordinate upstream keep-alive with this policy; initially disable it for this route to avoid reusing a closing connection.
  The socket unit stays active for the next request.

A Unix socket replaces the backend TCP port, not the HTTP protocol.
Unlike CGI, a warm process can reuse caches and database connections.
Unlike a permanently running service, it pays a cold start on the next burst and must persist anything it cannot afford to lose.
An ordinary server that only knows how to bind its own socket does **not** satisfy this contract.

## Discovery and release lifecycle

A user `apps.path` watches the top-level release directory with `PathChanged=`.
At user-manager startup and on each notification, a oneshot service compares complete, valid releases with the active `app@*.socket` instances.
Start missing sockets and stop obsolete sockets **and** their services.
Reconcile the whole set because notifications can coalesce; a template alone never creates instances.

- **Add:** stage outside the watched tree on the same filesystem, then rename the complete directory into place.
  Wait for the socket to become active before expecting API traffic.
- **Update:** publish the replacement and explicitly restart a running instance with `try-restart`.
  A name-only scan cannot distinguish two releases of the same app.
  Keep the previous release for rollback; do not assume the static and backend switch is atomic.
- **Remove:** move the release out of the tree, let discovery stop the instance and retain its state.

## Trust boundary

[The current server](./default.nix) runs Home Manager services under root's lingering user manager.
Do not run discovered executables there.
Use a dedicated unprivileged account with its own lingering user manager for discovery, sockets and applications.
Keep Caddy in its current manager and grant it socket access without making the sockets public.
Only the trusted deployer may replace releases; reject symlinks in published trees, especially under `public/`, since Caddy reads files as root.

This design is for mutually trusted applications, not arbitrary uploads.
They share a Unix identity and a browser origin; separate paths do not isolate scripts, credentials or storage.
Keep services with different access rules, background duties or incompatible lifecycles on their existing routes until reviewed individually.
