# Rustical subpath deployment is not supported upstream

Upstream Rustical does **not** support serving under a URL subpath (such as `/cal`).

In [upstream issue #148](https://github.com/lennart-k/rustical/issues/148) (`Consider option of having base URI`), the maintainer closed the request as completed **without implementing a base URI**: subpath support makes frontend URLs and templates messy, and the recommended solution is to serve Rustical on its own **subdomain** instead. Neither Rustical 0.20.3 nor `main` has a `base_path` / `base_uri` option in `src/config.rs`.

The local `base-path.patch` (`[http] base_path = "/cal"`), `package.nix`, and `test.py` have been removed so they are not carried or rebased across updates.

## Deployment approach

If Rustical is deployed again, give it a dedicated subdomain (for example `cal.xieby1.cn`) behind Caddy + Authelia at the root path, and forward host-root CalDAV/CardDAV discovery paths (`/.well-known/caldav`, `/.well-known/carddav`) to the unprefixed backend. Do not strip a subpath prefix in the reverse proxy, and do not reintroduce a local `base_path` patch.
