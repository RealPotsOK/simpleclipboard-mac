APP_NAME := Clipboard
BUNDLE_ID ?= com.kevin.clipboard
VERSION ?= 1.0.0
BUILD_NUMBER ?= 1
MACOSX_DEPLOYMENT_TARGET ?= 13.0
ARCHS ?= arm64 x86_64

BUILD_DIR := build
DIST_DIR := dist
APP_DIR := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS_DIR := $(APP_DIR)/Contents
MACOS_DIR := $(CONTENTS_DIR)/MacOS
RESOURCES_DIR := $(CONTENTS_DIR)/Resources
ARCH_BUILD_DIR := $(BUILD_DIR)/arch
TEST_BUILD_DIR := $(BUILD_DIR)/tests
BUILD_STAMP := $(BUILD_DIR)/.build-stamp
BUILD_CONFIG := $(BUILD_DIR)/.build-config
DEV_LOG := $(BUILD_DIR)/clipboard-dev.log
DEV_LOG_ABS := $(abspath $(DEV_LOG))
PACKAGE_PATH := $(DIST_DIR)/$(APP_NAME)-$(VERSION)-macOS.zip

INFO_PLIST := Resources/Info.plist
ENTITLEMENTS := Resources/Clipboard.entitlements
APP_ICON := Resources/AppIcon.icns
SOURCES := $(shell find Sources -name '*.swift' | sort)
TEST_SOURCES := Tests/ClipboardItemTests.swift Sources/ClipboardItem.swift

SWIFTC ?= swiftc
SWIFT_FLAGS ?= -O -warnings-as-errors
FRAMEWORKS := -framework AppKit -framework Carbon -framework ApplicationServices -framework ServiceManagement
SIGN_IDENTITY ?= -
CODESIGN_OPTIONS ?=
NOTARY_PROFILE ?=

-include local.mk

.PHONY: all build rebuild run dev install package release notarize verify test unit-test ci icon reset-accessibility reset-permissions signing-identities clean distclean help FORCE

all: build

help:
	@echo "Clipboard build targets:"
	@echo "  make build             Build a universal ad-hoc signed app"
	@echo "  make dev               Run the app with live development logs"
	@echo "  make verify            Build, test, and validate the app bundle"
	@echo "  make package           Create $(PACKAGE_PATH)"
	@echo "  make release SIGN_IDENTITY='Developer ID Application: ...'"
	@echo "  make notarize SIGN_IDENTITY='...' NOTARY_PROFILE='profile'"
	@echo "  make install           Install the current build in /Applications"
	@echo "  make reset-permissions Reset Accessibility and Automation permissions"

build: $(BUILD_STAMP)

rebuild: clean build

FORCE:

$(BUILD_CONFIG): FORCE
	@mkdir -p $(BUILD_DIR)
	@{ \
		echo "VERSION=$(VERSION)"; \
		echo "BUILD_NUMBER=$(BUILD_NUMBER)"; \
		echo "MACOSX_DEPLOYMENT_TARGET=$(MACOSX_DEPLOYMENT_TARGET)"; \
		echo "ARCHS=$(ARCHS)"; \
		echo "SWIFT_FLAGS=$(SWIFT_FLAGS)"; \
		echo "SIGN_IDENTITY=$(SIGN_IDENTITY)"; \
		echo "CODESIGN_OPTIONS=$(CODESIGN_OPTIONS)"; \
	} > $(BUILD_CONFIG).tmp
	@if ! cmp -s $(BUILD_CONFIG).tmp $(BUILD_CONFIG); then \
		mv $(BUILD_CONFIG).tmp $(BUILD_CONFIG); \
	else \
		rm $(BUILD_CONFIG).tmp; \
	fi

$(BUILD_STAMP): $(SOURCES) $(INFO_PLIST) $(ENTITLEMENTS) $(APP_ICON) Makefile $(BUILD_CONFIG)
	rm -rf $(APP_DIR) $(ARCH_BUILD_DIR)
	mkdir -p $(MACOS_DIR) $(RESOURCES_DIR) $(ARCH_BUILD_DIR)
	cp $(INFO_PLIST) $(CONTENTS_DIR)/Info.plist
	/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $(BUNDLE_ID)" $(CONTENTS_DIR)/Info.plist
	/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $(VERSION)" $(CONTENTS_DIR)/Info.plist
	/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(BUILD_NUMBER)" $(CONTENTS_DIR)/Info.plist
	cp $(APP_ICON) $(RESOURCES_DIR)/AppIcon.icns
	@set -e; binaries=""; \
	for arch in $(ARCHS); do \
		output="$(ARCH_BUILD_DIR)/$(APP_NAME)-$$arch"; \
		echo "Building $$arch..."; \
		$(SWIFTC) $(SWIFT_FLAGS) -target "$$arch-apple-macos$(MACOSX_DEPLOYMENT_TARGET)" $(FRAMEWORKS) $(SOURCES) -o "$$output"; \
		binaries="$$binaries $$output"; \
	done; \
	lipo -create $$binaries -output $(MACOS_DIR)/$(APP_NAME)
	codesign --force --deep --sign "$(SIGN_IDENTITY)" --entitlements $(ENTITLEMENTS) $(CODESIGN_OPTIONS) $(APP_DIR)
	touch $(BUILD_STAMP)

unit-test:
	mkdir -p $(TEST_BUILD_DIR)
	$(SWIFTC) -warnings-as-errors $(TEST_SOURCES) -o $(TEST_BUILD_DIR)/ClipboardItemTests
	$(TEST_BUILD_DIR)/ClipboardItemTests

verify: build unit-test
	BUNDLE_ID="$(BUNDLE_ID)" VERSION="$(VERSION)" Scripts/verify-app.sh $(APP_DIR)

test: verify

ci: clean
	$(MAKE) verify

run: build
	open $(APP_DIR)

dev: build
	@rm -f "$(DEV_LOG)"
	@touch "$(DEV_LOG)"
	@pkill -x $(APP_NAME) 2>/dev/null || true
	@echo "Starting $(APP_NAME) dev app. Logs: $(DEV_LOG_ABS)"
	@trap 'pkill -x $(APP_NAME) 2>/dev/null || true; exit 0' INT TERM EXIT; open -n "$(APP_DIR)" --args --dev-log-file "$(DEV_LOG_ABS)"; tail -n +1 -f "$(DEV_LOG)"

install: build
	@pkill -x $(APP_NAME) 2>/dev/null || true
	rm -rf /Applications/$(APP_NAME).app
	ditto $(APP_DIR) /Applications/$(APP_NAME).app
	open /Applications/$(APP_NAME).app

package: verify
	mkdir -p $(DIST_DIR)
	rm -f $(PACKAGE_PATH)
	ditto -c -k --sequesterRsrc --keepParent $(APP_DIR) $(PACKAGE_PATH)
	@echo "Created $(PACKAGE_PATH)"

release:
	@if [ "$(SIGN_IDENTITY)" = "-" ]; then \
		echo "release requires SIGN_IDENTITY='Developer ID Application: ...'" >&2; \
		exit 2; \
	fi
	$(MAKE) clean
	$(MAKE) package SIGN_IDENTITY="$(SIGN_IDENTITY)" CODESIGN_OPTIONS="--options runtime --timestamp"

notarize:
	@if [ "$(SIGN_IDENTITY)" = "-" ]; then \
		echo "notarize requires SIGN_IDENTITY='Developer ID Application: ...'" >&2; \
		exit 2; \
	fi
	@if [ -z "$(NOTARY_PROFILE)" ]; then \
		echo "notarize requires NOTARY_PROFILE='notarytool-keychain-profile'" >&2; \
		exit 2; \
	fi
	$(MAKE) release SIGN_IDENTITY="$(SIGN_IDENTITY)"
	xcrun notarytool submit $(PACKAGE_PATH) --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(APP_DIR)
	xcrun stapler validate $(APP_DIR)
	rm -f $(PACKAGE_PATH)
	ditto -c -k --sequesterRsrc --keepParent $(APP_DIR) $(PACKAGE_PATH)

icon:
	Scripts/generate-icon.sh

signing-identities:
	security find-identity -v -p codesigning

reset-accessibility: reset-permissions

reset-permissions:
	@pkill -x $(APP_NAME) 2>/dev/null || true
	tccutil reset Accessibility $(BUNDLE_ID)
	tccutil reset AppleEvents $(BUNDLE_ID)
	open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

clean:
	rm -rf $(BUILD_DIR)

distclean: clean
	rm -rf $(DIST_DIR)
