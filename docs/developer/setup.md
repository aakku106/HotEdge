---
description: "Build HotEdge from source on macOS 13+: SwiftPM requirements, commands, running tests and previewing the MkDocs documentation site."
---
# Development setup

HotEdge is a SwiftPM package targeting macOS 13 and later. The app has no third-party
Swift dependencies; the documentation site uses Python tooling only.

## Requirements

- macOS 13 or later with a Swift 6 toolchain (Xcode 16+ or the Command Line Tools).
- A Mac with a built-in Force Touch trackpad for testing real gestures.
- Python 3.11.5 or later for `make docs-serve` and `make docs-build`. The Makefile creates
  `.venv-docs/` with `python3`, so `python3` must resolve to that version.

## Clone and build

```sh
git clone https://github.com/aakku106/HotEdge.git
cd HotEdge
make build          # or: swift build
make test           # or: swift test
make run            # builds HotEdge.app and opens it
```

## Common commands

| Command | What it does |
| --- | --- |
| `make build` | Compiles the package with the SDK linker flags used by the app bundle. |
| `make test` | Runs the full unit-test suite. |
| `make app` | Assembles a release `HotEdge.app` in the repository root. |
| `make run` | Builds `HotEdge.app` and opens it. |
| `make install` | Builds and copies `HotEdge.app` to `/Applications` (set `INSTALL_DIR` to change the destination). |
| `make dev` | Builds the local `XHotEdge.app` test build, copies settings and opens Settings. |
| `make snapshots` | Renders the HUD and settings states at 2× into `Snapshots/`. |
| `make dump-touches` | Prints raw trackpad contacts for 30 seconds. |
| `make docs-serve` | Previews the documentation site locally on port 8000. |
| `make docs-build` | Builds the documentation site with strict warning checks. |
| `make clean` | Removes build products and app bundles. |

`make docs-serve` and `make docs-build` create an ignored `.venv-docs/` virtual
environment on first use and install [`requirements-docs.txt`](https://github.com/aakku106/HotEdge/blob/main/requirements-docs.txt).
See [Testing](testing.md) for focused tests and snapshots, and [Debugging](debugging.md)
for the hardware diagnostic flags.

## Code signing

`make app` and `./scripts/build-app.sh` stamp the root `VERSION` file into `Info.plist` and
sign the bundle with the first available identity:

1. Local `"HotEdge Local Signing"` certificate.
2. Any Apple Development or Developer ID Application identity.
3. Ad-hoc signing (`codesign --sign -`) as a last resort.

A stable identity keeps Accessibility permission across rebuilds. Ad-hoc signing ties the
permission to the binary hash, so macOS asks for Accessibility again after every rebuild.
No certificates are required to build or run the app.

## Repository layout

```
Sources/
  HotEdge/              CLI flags and app startup
  HotEdgeCore/
    Model/              Settings, EdgeGeometry, SlideEngine, SystemHUDStepper
    Multitouch/         MultitouchSupport bindings and TrackpadMonitor
    System/             audio, brightness, media, Music Behavior, actions, permissions
    UI/                 HUD, settings window, status item, theme
Tests/HotEdgeCoreTests/ unit tests and snapshot renderers
docs/
  user/                 end-user guides (published docs site)
  developer/            contributor guides (published docs site)
  screenshots/          app screenshots used in documentation
  assets/               site icon and stylesheet
  llms.txt              LLM/agent summary and documentation index
  robots.txt            crawler rules and sitemap URL
hooks/
  llms.py               generates per-page Markdown copies and llms-full.txt
overrides/
  main.html             SEO metadata, structured data and social tags
  partials/             accessible logo, search and page action overrides
scripts/                app bundles, install, dev build, Homebrew cask helper
.github/workflows/      CI, release and documentation deployment
mkdocs.yml              documentation site configuration
CONTRIBUTING.md         contribution rules and review checklist
```

## Documentation workflow

The documentation site is built with [Material for MkDocs](https://squidfunk.github.io/mkdocs-material/)
from the Markdown files in `docs/`.

- Author user guides in `docs/user/` and developer guides in `docs/developer/`.
- Keep images in `docs/screenshots/` (app screenshots) or `docs/assets/` (site assets).
- Update `mkdocs.yml` when adding or renaming pages so navigation stays in sync.
- Keep `docs/llms.txt` in sync with the navigation; `hooks/llms.py` generates a raw
  Markdown copy of each page and `llms-full.txt` during the build.
- Run `make docs-build` before opening a pull request; it fails on broken links, missing
  anchors or warnings.
- `.github/workflows/docs.yml` builds the site on documentation pull requests and deploys
  to GitHub Pages from `main`.

One-time repository setup: after merging the docs workflow, open **Settings → Pages** and
set **Build and deployment → Source** to **GitHub Actions**. The site is then published at
<https://www.adarashagaihre.com.np/HotEdge/>.

## Next steps

- [Architecture](architecture.md) — how the touch pipeline, UI and system controllers fit
  together.
- [Testing](testing.md) — unit tests, visual snapshots and the XHotEdge developer build.
- [Debugging](debugging.md) — diagnostics on real hardware.
- [Releasing](releasing.md) — versioning and the tag-driven release workflow.
- [Contributing](https://github.com/aakku106/HotEdge/blob/main/CONTRIBUTING.md) — PR rules
  and good first issues.
