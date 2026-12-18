APP := build/CommandTab.app
SIGN_IDENTITY ?= -
export APP SIGN_IDENTITY
ICONSET := .build/AppIcon.iconset
export CLANG_MODULE_CACHE_PATH := $(CURDIR)/.build/ModuleCache

# Standalone Command Line Tools ship Swift Testing outside Xcode's search paths.
DEVELOPER := $(shell xcode-select -p)
ifneq ($(wildcard $(DEVELOPER)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib),)
TEST_FLAGS := -Xswiftc -plugin-path -Xswiftc "$(DEVELOPER)/usr/lib/swift/host/plugins/testing" \
              -Xlinker -rpath -Xlinker "$(DEVELOPER)/Library/Developer/Frameworks"
endif

.PHONY: app update test
app update: .build/AppIcon.icns
	swift build -c release
	plutil -lint Resources/Info.plist Resources/*.lproj/Localizable.strings
	swift Tools/PackageApp.swift $@

.build/AppIcon.png: Resources/AppIcon.svg
	mkdir -p .build
	sips -s format png "$<" --out "$@"

.build/AppIcon.icns: .build/AppIcon.png
	mkdir -p "$(ICONSET)"
	@set -e; for size in 16 32 128 256 512; do \
		sips -Z $$size "$<" --out "$(ICONSET)/icon_$${size}x$${size}.png" >/dev/null; \
		sips -Z $$((size * 2)) "$<" --out "$(ICONSET)/icon_$${size}x$${size}@2x.png" >/dev/null; \
	done
	iconutil -c icns "$(ICONSET)" -o "$@"

# Closing the focused NSWindow in an accessory process can end the AppKit
# session while another test is still waiting for a timer or the Dock.
# Require fresh, complete reports even if a runner exits early with status 0.
FOCUS_TEST := sameApplicationWindowsWithIdenticalTitles
test:
	@mkdir -p .build
	@: > .build/tests.xml && : > .build/focus.xml
	swift test --disable-xctest $(TEST_FLAGS) --skip "$(FOCUS_TEST)" --xunit-output .build/tests.xml
	@test "$$(xmllint --xpath 'count(//testcase[not(skipped)])' .build/tests.xml)" -gt 0
	swift test --disable-xctest --skip-build --filter "$(FOCUS_TEST)" --xunit-output .build/focus.xml
	@test "$$(xmllint --xpath 'count(//testcase[starts-with(@name,"$(FOCUS_TEST)") and not(skipped)])' .build/focus.xml)" = 1
