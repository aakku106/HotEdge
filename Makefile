APP := HotEdge
BUNDLE := $(APP).app
DEV_APP := XHotEdge
DEV_BUNDLE := $(DEV_APP).app
INSTALL_DIR ?= /Applications

# Keep the linked SDK version accurate so SwiftUI/AppKit adopt modern system
# design (Liquid Glass on macOS 26+) while still running on macOS 13+.
SDK_VERSION := $(shell xcrun --sdk macosx --show-sdk-version 2>/dev/null || echo 26.0)
LINKER_FLAGS := -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker $(SDK_VERSION)

DOCS_VENV := .venv-docs
DOCS_PYTHON := $(DOCS_VENV)/bin/python
DOCS_MKDOCS := $(DOCS_VENV)/bin/mkdocs
DOCS_STAMP := $(DOCS_VENV)/.installed

.PHONY: all build app run dev test snapshots install uninstall clean dump-touches docs-serve docs-build

all: app

build:
	swift build $(LINKER_FLAGS)

# Builds $(APP).app in the repository root.
app:
	./scripts/build-app.sh

run: app
	open "$(BUNDLE)"

# Builds $(DEV_BUNDLE) (local developer test build only), copies settings and opens it.
dev:
	./scripts/dev-app.sh

test:
	swift test $(LINKER_FLAGS)

# Renders every UI state to ./Snapshots for visual review.
snapshots:
	HOTEDGE_SNAPSHOT_DIR="$(CURDIR)/Snapshots" swift test $(LINKER_FLAGS) --filter "HUDLayoutTests|SettingsWindowTests"
	@echo "Snapshots written to $(CURDIR)/Snapshots"

install:
	INSTALL_DIR="$(INSTALL_DIR)" ./scripts/install.sh

uninstall:
	rm -rf "$(INSTALL_DIR)/$(BUNDLE)"

clean:
	rm -rf .build "$(BUNDLE)" "$(DEV_BUNDLE)"

# Prints raw trackpad contacts — useful when tuning edge geometry.
dump-touches:
	swift run $(LINKER_FLAGS) HotEdge --dump-touches

$(DOCS_STAMP): requirements-docs.txt
	python3 -m venv $(DOCS_VENV)
	$(DOCS_PYTHON) -m pip install --upgrade pip
	$(DOCS_PYTHON) -m pip install -r requirements-docs.txt
	@touch $(DOCS_STAMP)

# Previews the documentation site at http://127.0.0.1:8000/.
docs-serve: $(DOCS_STAMP)
	$(DOCS_MKDOCS) serve

# Builds the documentation site in strict mode, failing on warnings.
docs-build: $(DOCS_STAMP)
	$(DOCS_MKDOCS) build --strict
