# Roll out directory-deployed web applications

Follow [ARCH.md](./ARCH.md) in order.
Keep `/web/` and existing proxy routes working throughout.
Use disposable releases, state and identities for local checks; no production activation until the pilot.

## Prove socket activation with one local app

- [ ] Build a minimal `server/main` HTTP fixture that reports its name, PID and request path, supports a slow response and persists a counter in `STATE_DIRECTORY`.
  For example, use Python's `socket.socket(fileno=3)` with `aiohttp.web.SockSite` to serve HTTP on the inherited listener.
- [ ] Run `app@.socket` and `app@.service` in a disposable non-root user manager with a short test idle timeout.
  Start only `app@notes.socket` and use `curl --unix-socket` to exercise it without Caddy.
  Verify that `server/main` runs with `server/` as its working directory.
- [ ] Check that the first request succeeds cold, a burst reuses the PID, a slow request finishes, and idle exit leaves the socket active.
  The next request must get a new PID and the previous counter value.
  Verify that requests arriving during idle shutdown are not lost.

## Prove one Caddy route can serve two apps

- [ ] Add a reusable `/apps/` route fragment under [caddy/](./caddy/) and test it before enabling it on the real site.
  Use the packaged Caddy, temporary paths and synthetic Authelia identities as in the [XingYao fixture](./caddy/xingyao/test.py).
- [ ] Run `caddy validate` and send alternating requests to two manually started socket instances through the same proxy.
  Verify the correct app, stripped API path, query, POST body and authenticated identity on each request.
  Check `/api`, `/api/`, `/apiary`, relative assets and trailing-slash redirects.
- [ ] Confirm a static request never starts a backend and a missing socket never serves a file.
  Check signed-out and non-admin denial, original-path authorization, forged identity removal, invalid names and path containment.
  Neither files under `server/` nor application state may be served as static content.

## Automate directory discovery

- [ ] Add the user-manager startup scan, `apps.path` and an idempotent oneshot reconciler for the `app@` units.
  Require a valid app name, real `public/` and `server/` directories and an executable regular file at `server/main`.
  Check that discovery accepts a single-file `server/` and rejects a flat `server` executable or a missing or non-executable `main`.
  Restrict changes to managed instances; never remove state.
- [ ] Verify pre-existing releases at startup, two quick additions, an invalid release, repeated scans, removal while running and re-addition.
  Confirm no manual unit enablement, Caddy reload or backend TCP port is needed.
- [ ] Exercise staged replacement and rollback under the same name.
  Verify `try-restart` updates a warm process without waking a cold one and that state survives both operations.

## Pilot on the server

- [ ] Package the app-side units separately from [root's server module](./default.nix).
  Provision a dedicated non-root account with lingering, a deployer-owned release tree and private writable state.
  Generate Caddy's socket prefix from the same account configuration.
- [ ] Verify release ownership and symlink checks **before publication**, not just during discovery.
  Check that the app cannot modify releases, Caddy can reach the listener and unrelated users cannot.
- [ ] Enable the route in [caddy/default.nix](./caddy/default.nix) and publish one noncritical app.
  Check authenticated static and API access, idle reactivation, logout and reboot recovery, and the existing `/web/` and portal routes.
- [ ] Rehearse rollback: remove the pilot release, verify the instance stops, restore the previous Caddy configuration and retain the state directory.

## Evaluate existing services individually

- [ ] Start with one [Sixu](./sixu/default.nix) or [Circle](./circle/default.nix) instance only if its upstream supports inherited sockets and idle exit without losing background work.
  Preserve its public URL, access policy and data ownership; test on a copy before switching the original route.
- [ ] Before each cutover, back up state and record the old unit and upstream.
  Verify reads, writes and restart persistence with only one writer; roll back to the old service if any check fails.
  Retire the old listener only after verification.
- [ ] Review [XingYao](./caddy/xingyao/README.md) separately for its team policy, base path and Git authorship.
  Leave Authelia, Syncthing, the remote Pi bridge and cgit's FastCGI setup unchanged unless a separate migration is justified.
