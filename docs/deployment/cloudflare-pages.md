# Cloudflare Pages — Beta deployment

The friends/family beta of the Race Fueling Planner ships as a Flutter web build
on Cloudflare Pages, served from a `*.pages.dev` subdomain. This doc records the
project layout, the connection steps, and the parking lot of custom domains to
consider once the beta proves out.

## TL;DR

| Setting               | Value                                  |
| --------------------- | -------------------------------------- |
| Project type          | Cloudflare Pages, Git-connected        |
| Production branch     | `main`                                 |
| Build command         | `bash scripts/cloudflare-build.sh`     |
| Build output dir      | `packages/app/build/web`               |
| Root directory        | _(leave blank — repo root)_            |
| Node version          | `20` (build script does not need Node) |
| Environment variables | _(none required for the beta)_         |

## Domain plan

### Today

`<project>.pages.dev` — Cloudflare auto-generates this when the project is
created. Preview deployments get `<branch>.<project>.pages.dev` automatically.

### Future custom domains (parking lot)

> **TODO (Milan):** paste the shortlist you and I went through in the previous
> session into the table below. I lost the suggestions during the session
> handoff and didn't want to invent them. Keep this section so we can pick when
> we move off `*.pages.dev`.

| Candidate     | Registrar / availability | Notes |
| ------------- | ------------------------ | ----- |
| _(pending)_   |                          |       |
|               |                          |       |
|               |                          |       |
|               |                          |       |

Operational notes for when we promote one of these:

- Cloudflare Pages → Custom domains → add the domain → Cloudflare auto-issues a
  cert if the zone is on Cloudflare; otherwise CNAME `@` (or `www`) to the
  `*.pages.dev` host.
- Keep the `*.pages.dev` URL alive as the canonical preview / backup link.
- Update `web/manifest.json#start_url` only if we move to a non-root subpath
  (we won't for an apex domain).

## One-time setup

1. Push this branch / merge to `main`.
2. In Cloudflare dashboard → Workers & Pages → Create → Pages → Connect to Git.
3. Pick the GitHub repo, grant access if prompted.
4. Production branch: `main`. Preview branches: all.
5. Framework preset: **None** (Flutter is not on the preset list).
6. Build command: `bash scripts/cloudflare-build.sh`
7. Build output directory: `packages/app/build/web`
8. Root directory: leave blank.
9. Save and deploy.

The first build clones the Flutter SDK onto the build image (~2 minutes added).
Subsequent builds reuse the cached SDK directory.

## Local sanity check

```bash
# from the repo root
flutter pub get
cd packages/app && flutter build web --release
# open packages/app/build/web/index.html via a static server
python3 -m http.server --directory build/web 8000
```

Confirm:

- App loads on `http://localhost:8000/`
- Refreshing a deep link (e.g. `/whatever`) still serves the app (this is what
  the `_redirects` SPA fallback gives us in production).
- Browser console shows no 404s.

## Files that make this work

| Path                                    | Purpose                                              |
| --------------------------------------- | ---------------------------------------------------- |
| `scripts/cloudflare-build.sh`           | Pages build entrypoint; installs Flutter + builds.   |
| `packages/app/web/_redirects`           | SPA catch-all so client routes work after F5.        |
| `packages/app/web/_headers`             | Security headers + cache-control split per asset.    |
| `packages/app/pubspec.yaml`             | `version: 1.0.0-beta.1` — bumped for the beta cut.   |
| `packages/app/web/index.html`           | `<title>`, description, `apple-mobile-web-app-title`. |
| `packages/app/web/manifest.json`        | PWA name + colors + description.                     |

Flutter's web build copies everything under `packages/app/web/` verbatim into
`build/web/`, so `_redirects` and `_headers` land where Cloudflare looks for
them.

## What's intentionally deferred

- **Content-Security-Policy.** Flutter web ships inline scripts, WASM, and
  CanvasKit assets; a wrong CSP silently breaks the app. We'll add a tested CSP
  once we know which Flutter renderer (HTML vs CanvasKit) we're standardizing
  on and whether we plug in any analytics. For now the `_headers` file ships
  the non-CSP transport / framing / referrer hygiene.
- **Wrangler / Direct Upload via GitHub Actions.** Skipped for the beta — the
  Git integration is enough. If Cloudflare's Flutter install starts to feel
  flaky on free-tier minutes, switch to a GHA job that runs the build and
  invokes `wrangler pages deploy ./packages/app/build/web`.
- **Service worker strategy.** Flutter generates `flutter_service_worker.js`;
  the `_headers` rule marks it `max-age=0, must-revalidate` so users pick up new
  versions on the next reload.
- **Custom 404 page.** SPA catch-all handles the client-side cases; we'll add a
  designed 404 alongside the first real custom domain.

## Rollback

`Cloudflare Pages → Project → Deployments → ⋯ → Rollback to this deployment`
on any prior green deployment. Auto-saved history makes the beta loop safe to
push to.
