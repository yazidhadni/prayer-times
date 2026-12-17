# Builds with plain `swiftc` (no SwiftPM), so it works with Command Line Tools 15.0,
# whose SwiftPM fails with "unable to lookup item 'PlatformPath'".
# Package.swift is kept for when the toolchain is updated / for Xcode later.

APP_NAME   := PrayerTimes
ADHAN_TAG  := 1.5.0
ADHAN_DIR  := .deps/adhan-swift
OBJ        := build/obj
APP_BUNDLE := build/$(APP_NAME).app
INSTALL_TO := /Applications/$(APP_NAME).app
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# Executable put in the bundle, and whether the Google OAuth client goes in too.
# `dmg` overrides both to ship a universal binary without the OAuth client.
BIN        := $(OBJ)/$(APP_NAME)
WITH_OAUTH := 1
# No version in the name: the "latest release" download link stays stable.
DMG        := build/$(APP_NAME).dmg

ARCH       := $(shell uname -m)
TARGET     := -target $(ARCH)-apple-macos13.0
SWIFTC     := swiftc $(TARGET) -O
LIB_FLAGS  := -parse-as-library -emit-library -static -emit-module

ADHAN_SRC  = $(shell find $(ADHAN_DIR)/Sources -name '*.swift' 2>/dev/null)
CORE_SRC   := $(wildcard Sources/PrayerCore/*.swift)
APP_SRC    := $(wildcard Sources/PrayerTimesApp/*.swift)
CHECKS_SRC := $(wildcard Sources/PrayerCoreChecks/*.swift)

.PHONY: all build app install run check clean icon dmg

all: app

$(ADHAN_DIR):
	git clone --quiet --depth 1 --branch $(ADHAN_TAG) https://github.com/batoulapps/adhan-swift $(ADHAN_DIR)

$(OBJ)/libAdhan.a: | $(ADHAN_DIR)
	mkdir -p $(OBJ)
	$(SWIFTC) $(LIB_FLAGS) -module-name Adhan -emit-module-path $(OBJ)/Adhan.swiftmodule \
		$(ADHAN_SRC) -o $@

$(OBJ)/libPrayerCore.a: $(CORE_SRC) $(OBJ)/libAdhan.a
	$(SWIFTC) $(LIB_FLAGS) -module-name PrayerCore -emit-module-path $(OBJ)/PrayerCore.swiftmodule \
		-I $(OBJ) $(CORE_SRC) -o $@

$(OBJ)/$(APP_NAME): $(APP_SRC) $(OBJ)/libPrayerCore.a
	$(SWIFTC) -parse-as-library -I $(OBJ) -L $(OBJ) -lPrayerCore -lAdhan $(APP_SRC) -o $@

$(OBJ)/checks: $(CHECKS_SRC) $(OBJ)/libPrayerCore.a
	$(SWIFTC) -I $(OBJ) -L $(OBJ) -lPrayerCore -lAdhan $(CHECKS_SRC) -o $@

build: $(OBJ)/$(APP_NAME)

check: $(OBJ)/checks
	$(OBJ)/checks

# Assemble a signed .app bundle (ad-hoc signature, no Xcode needed).
app: $(BIN)
	rm -rf $(APP_BUNDLE)
	mkdir -p $(APP_BUNDLE)/Contents/MacOS $(APP_BUNDLE)/Contents/Resources
	cp $(BIN) $(APP_BUNDLE)/Contents/MacOS/$(APP_NAME)
	cp Resources/Info.plist $(APP_BUNDLE)/Contents/Info.plist
	@# Fresh build number so LaunchServices / Notification Center drop their cached icon.
	/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $$(date +%Y%m%d%H%M%S)" $(APP_BUNDLE)/Contents/Info.plist
	cp Resources/AppIcon.icns $(APP_BUNDLE)/Contents/Resources/AppIcon.icns
	@# Google OAuth client (gitignored). Without it, Google Calendar sync is disabled.
	if [ "$(WITH_OAUTH)" = 1 ] && [ -f Resources/GoogleOAuth.plist ]; then cp Resources/GoogleOAuth.plist $(APP_BUNDLE)/Contents/Resources/; \
	else echo "Note: no Google OAuth client in this build, Google Calendar sync disabled"; fi
	codesign --force --sign - $(APP_BUNDLE)
	@echo "Built $(APP_BUNDLE)"

# Shareable disk image for people without developer tools: universal binary
# (Apple silicon + Intel), no Google OAuth client, drag-to-Applications layout.
# Ad-hoc signed and not notarized, so the first launch needs
# System Settings -> Privacy & Security -> Open Anyway (see README).
dmg:
	$(MAKE) build ARCH=arm64 OBJ=build/obj-arm64
	$(MAKE) build ARCH=x86_64 OBJ=build/obj-x86_64
	mkdir -p build/universal
	lipo -create build/obj-arm64/$(APP_NAME) build/obj-x86_64/$(APP_NAME) -output build/universal/$(APP_NAME)
	rm -rf build/dmg
	$(MAKE) app BIN=build/universal/$(APP_NAME) APP_BUNDLE=build/dmg/$(APP_NAME).app WITH_OAUTH=0
	ln -s /Applications build/dmg/Applications
	hdiutil create -volname "Prayer Times" -srcfolder build/dmg -format UDZO -ov -o $(DMG)
	@echo "Built $(DMG)"

install: app
	-pkill -x $(APP_NAME)
	rm -rf $(INSTALL_TO)
	cp -R $(APP_BUNDLE) $(INSTALL_TO)
	@# Only the installed copy should own the bundle id, with its current icon.
	-$(LSREGISTER) -u $(APP_BUNDLE)
	$(LSREGISTER) -f $(INSTALL_TO)
	@# Notification Center caches app icons; restart it to pick up the new one.
	-killall NotificationCenter usernoted 2>/dev/null
	@echo "Installed to $(INSTALL_TO)"

run: install
	open $(INSTALL_TO)

# Regenerate Resources/AppIcon.icns from scripts/AppIcon.swift (vector drawing,
# every size rendered natively). The .icns is committed, so `app` doesn't need this.
icon:
	mkdir -p build
	swiftc $(TARGET) scripts/AppIcon.swift -o build/make-icon
	rm -rf build/AppIcon.iconset
	build/make-icon build/AppIcon.iconset
	iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns

clean:
	rm -rf build .deps .build
