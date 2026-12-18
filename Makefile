# Leave APP unset for automatic discovery. Preserve literal paths from either
# the environment or the command line, including spaces and dollar signs.
ifneq ($(origin APP),undefined)
override APP := $(value APP)
export APP
endif
SIGN_IDENTITY ?= -
export SIGN_IDENTITY
# Never inherit a permission reset request from the shell environment.
ifneq ($(origin RESET_ACCESSIBILITY),command line)
unexport RESET_ACCESSIBILITY
endif
ICONSET := .build/AppIcon.iconset
export CLANG_MODULE_CACHE_PATH := $(CURDIR)/.build/ModuleCache

# Standalone Command Line Tools ship Swift Testing outside Xcode's search paths.
DEVELOPER := $(shell xcode-select -p)
ifneq ($(wildcard $(DEVELOPER)/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib),)
TEST_FLAGS := -Xswiftc -plugin-path -Xswiftc "$(DEVELOPER)/usr/lib/swift/host/plugins/testing" \
              -Xlinker -rpath -Xlinker "$(DEVELOPER)/Library/Developer/Frameworks"
endif

.PHONY: app update locations login-guide test test-package
app update: .build/AppIcon.icns
	swift build -c release
	plutil -lint Resources/Info.plist Resources/*.lproj/Localizable.strings
	swift Tools/PackageApp.swift $@

locations login-guide:
	swift Tools/PackageApp.swift $@

test-package: Tools/PackageApp.swift Tools/PackageAppTests.swift
	{ cat $^; echo 'try testPackaging()'; } | swift -D PACKAGE_APP_TESTS -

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
# Run Swift Testing serially so AppKit setup cannot starve the synthetic Tab sequence.
FOCUS_TEST := sameApplicationWindowsWithIdenticalTitles
test:
	@mkdir -p .build
	@: > .build/tests.xml && : > .build/focus.xml
	swift test --no-parallel --disable-xctest $(TEST_FLAGS) --skip "$(FOCUS_TEST)" --xunit-output .build/tests.xml
	@test "$$(xmllint --xpath 'count(//testcase[not(skipped)])' .build/tests.xml)" -gt 0
	swift test --disable-xctest --skip-build --filter "$(FOCUS_TEST)" --xunit-output .build/focus.xml
	@test "$$(xmllint --xpath 'count(//testcase[starts-with(@name,"$(FOCUS_TEST)") and not(skipped)])' .build/focus.xml)" = 1
