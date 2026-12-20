# Releasing

Pushing a `vX.Y.Z` tag runs `.github/workflows/release.yml`: signed APK + web build,
GitHub Release, F-Droid Pages (`https://klas96.github.io/fdroid/repo`), klasholmgren.se,
and optionally itch.io. `workflow_dispatch` is a dry run by default and publishes nothing.

## F-Droid

The `fdroid` job runs only after `github-release` has published the tag and its
`.apk` asset. It does not clone `Klas96/fdroid` or commit the APK. Echoes APKs
are over GitHub's 100 MB git file limit, so
[`.github/workflows/deploy-pages.yml`](https://github.com/Klas96/fdroid/blob/master/.github/workflows/deploy-pages.yml)
in `Klas96/fdroid` downloads `echoes-of-elysium-<version>.apk` (and the
`.apk.sha256` sidecar, when present) from this repo's GitHub Releases. Which
releases it keeps is configured in that repo's `external-releases.yml`.

After the release exists, this repo sends:

`POST https://api.github.com/repos/Klas96/fdroid/dispatches`

with `event_type: publish-fdroid` and a `client_payload` (repo, tag, version,
version code, APK name). That starts **Deploy F-Droid Pages**, which rebuilds
and signs the index and deploys it. A non-2xx response fails the job. The
dispatch step only confirms that GitHub accepted the event. The Pages run
itself is on `Klas96/fdroid`.

`GITHUB_TOKEN` in this repository cannot dispatch a workflow in another
repository. The previous `FDROID_DEPLOY_KEY` is an SSH deploy key and cannot
call that API. Create a fine-grained personal access token that can **write
Contents** on `Klas96/fdroid` and store it as the Actions secret
**`FDROID_DISPATCH_TOKEN`**. HTTP 401, 403, or 404 from the dispatch call means
that secret is missing or was not granted Contents write on `Klas96/fdroid`.
The repo-signing secrets `FDROID_KEYSTORE_BASE64` and `FDROID_KEYSTORE_PASS`
belong on `Klas96/fdroid` now. This workflow no longer reads them.

The store listing and screenshots are maintained in `Klas96/fdroid`
(`metadata/se.klasholmgren.echoesofelysium.yml`). `fdroid/metadata.yml` here is
a reference copy and is not copied on release.

**Rebuild F-Droid index** (Actions → `rebuild-fdroid-index.yml`) sends the same
`publish-fdroid` event without creating a new Echoes release. Pages still
publishes the newest release APKs already on GitHub.

## itch.io (butler)

The `itch` job is skipped until both of these are set (Settings → Secrets and variables → Actions):

- **Variable** `ITCH_GAME` — `user/game`, e.g. `klas96/echoes-of-elysium`.
- **Secret** `BUTLER_API_KEY` — from https://itch.io/user/settings/api-keys (or `butler login`).

It pushes two channels with `--userversion X.Y.Z`:

- `html5` — the web build, with `<base href>` rewritten to `./` (itch serves games from a CDN subpath in an iframe).
- `android` — the signed APK.

One-time setup on the itch.io project page (after the first push):

1. Kind of project: **HTML**. On the `html5` upload tick **"This file will be played in the browser"**;
   tag the `android` upload as Android.
2. Embed options: set a viewport (e.g. 1280×720 or a portrait size), enable the **Fullscreen button**,
   consider "Mobile friendly". Enable **SharedArrayBuffer support** only if a multi-threaded/wasm build needs it
   (it sets COOP/COEP headers and can break external embeds).
3. Limits: itch HTML5 uploads must be ≤ 1 GB extracted, ≤ 1000 files, and each file ≤ 200 MB.
