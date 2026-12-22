# Releasing

Releases are tag-driven. Pushing an annotated `v*` tag that matches the root `VERSION` file
runs the release workflow; no release binary is attached from ordinary pushes or pull
requests.

## Version sources

Keep these in sync:

- `VERSION` at the repository root — the source stamped into `Info.plist` by
  `scripts/build-app.sh`.
- `HotEdgeVersion.marketingFallback` in `Sources/HotEdgeCore/Version.swift` — the fallback
  used when running from `swift run` or tests (not from an app bundle).

The release workflow fails if the pushed tag version does not match `VERSION`. Also add a
matching `## [x.y.z]` section to `CHANGELOG.md`.

## Release checklist

1. Run `make test`, `make snapshots`, `make app` and `make docs-build` locally as needed.
2. Bump `VERSION` and `HotEdgeVersion.marketingFallback`, and update `CHANGELOG.md`.
3. Commit and push `main`.
4. Tag the release and push the tag:

   ```sh
   git tag -a v0.0.2 -m "HotEdge 0.0.2"
   git push origin v0.0.2
   ```

5. Watch the **Release** workflow finish and check the GitHub release.

You can also run the Release workflow by hand with **workflow_dispatch**; it builds the
version already in `VERSION`. Creating a GitHub release with a new `v*` tag also works,
because GitHub creates the tag that triggers the workflow.

## What the release workflow does

`.github/workflows/release.yml` runs on macOS (`macos-26`, arm64-only for prebuilt
releases):

1. Resolves the version and verifies a pushed tag matches `VERSION`.
2. Runs `make test`.
3. Builds `HotEdge.app`, verifies the signature, zips it as `HotEdge-<version>.zip`, and
   computes its SHA-256 checksum. The runner has no signing certificate, so the release is
   ad-hoc signed and not notarized.
4. Composes release notes from `docs/social-preview.png`, Homebrew/manual install
   instructions, the matching `CHANGELOG.md` section and the checksum.
5. Creates or updates the GitHub release and uploads the zip.
6. Clones `aakku106/homebrew-tap`, runs
   [`scripts/update-homebrew-cask.sh`](https://github.com/aakku106/HotEdge/blob/main/scripts/update-homebrew-cask.sh)
   to regenerate `Casks/hotedge.rb` with the new version and checksum, and pushes it.

The Homebrew step requires the `HOMEBREW_TAP_TOKEN` repository secret with write access
(`contents: write`) to `aakku106/homebrew-tap`. The cask is arm64-only and requires macOS
Ventura or later. See the [Homebrew tap](https://github.com/aakku106/homebrew-tap).

The prebuilt zip is arm64-only; Intel Macs build from source as described in
[Development setup](setup.md).

## Documentation deployment

`.github/workflows/docs.yml` builds the Material for MkDocs site and deploys it to GitHub
Pages when `main` changes, plus manually via **workflow_dispatch**. It also validates the
build on documentation pull requests.

One-time setup: in the repository's **Settings → Pages**, set **Build and deployment →
Source** to **GitHub Actions**. The site is published at
<https://aakku106.github.io/HotEdge/>.

## Pull-request CI

`.github/workflows/ci.yml` runs on pull requests and manual dispatch only — not every push.
It builds a release binary, runs `make test`, assembles and ad-hoc signs `HotEdge.app`, and
verifies the code signature. Fixes included in a release should already be on `main`
before tagging.
