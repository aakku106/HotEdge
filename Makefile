APP := HotEdge
BUNDLE := $(APP).app
DEV_APP := XHotEdge
DEV_BUNDLE := $(DEV_APP).app
INSTALL_DIR ?= /Applications

# Keep the linked SDK version accurate so SwiftUI/AppKit adopt modern system
# design (Liquid Glass on macOS 26+) while still running on macOS 13+.
SDK_VERSION := $(shell xcrun --sdk macosx --show-sdk-version 2>/dev/null || echo 26.0)
LINKER_FLAGS := -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker $(SDK_VERSION)

.PHONY: all build app run dev test snapshots install uninstall clean dump-touches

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
