# switchlang: switch the keyboard layout with Caps Lock on key down.
#
#   make            build build/switchlang.app (release, signed)
#   make install    copy the app to ~/Applications, start it as a LaunchAgent
#   make uninstall  stop it, remove the LaunchAgent and the app, drop the remap
#   make status     launchd state of the agent
#   make log        follow the agent log
#   make run        run the freshly built binary in the foreground
#
# SIGN_IDENTITY defaults to ad-hoc ("-"): macOS then ties the Accessibility
# grant to this exact build, and it has to be granted again after every
# reinstall. A real signing identity keeps the grant across rebuilds.

VERSION       ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo 0.0.0)
SIGN_IDENTITY ?= -
MACOS_MIN     ?= 13.0
ARCH          ?= $(shell uname -m)
LABEL         := com.falaleev.switchlang

SRC       := $(wildcard Sources/switchlang/*.swift)
APP       := build/switchlang.app
BIN       := build/switchlang
DEST      := $(HOME)/Applications/switchlang.app
EXECUTABLE := $(DEST)/Contents/MacOS/switchlang
PLIST     := $(HOME)/Library/LaunchAgents/$(LABEL).plist
LOG       := $(HOME)/Library/Logs/switchlang.log
DOMAIN    := gui/$(shell id -u)

# System shortcut 60 "Select the previous input source". Bound to F18 (key
# code 79, function-key flag 0x800000) it switches the layout while Secure
# Input is on (a focused password field), when no event tap sees the key.
# Otherwise switchlang swallows F18 first and the shortcut never fires.
HOTKEYS          := com.apple.symbolichotkeys
ACTIVATE         := /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings
HOTKEY_F18       := <dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>79</integer><integer>8388608</integer></array><key>type</key><string>standard</string></dict></dict>
HOTKEY_DEFAULT   := <dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>262144</integer></array><key>type</key><string>standard</string></dict></dict>

.PHONY: all build app install uninstall status log run clean

all: app

build: $(BIN)

# plain swiftc: one source file needs no SwiftPM
$(BIN): $(SRC)
	mkdir -p build
	swiftc -O -target $(ARCH)-apple-macos$(MACOS_MIN) -o $@ $(SRC)

app: build
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp $(BIN) $(APP)/Contents/MacOS/switchlang
	sed 's/@VERSION@/$(VERSION)/g' Resources/Info.plist > $(APP)/Contents/Info.plist
	codesign --force --options runtime --sign "$(SIGN_IDENTITY)" --identifier $(LABEL) $(APP)
	codesign --verify --strict $(APP)
	@echo "built $(APP) ($(VERSION))"

install: app
	launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null || true
	rm -rf $(DEST)
	mkdir -p $(dir $(DEST)) $(dir $(PLIST))
	cp -R $(APP) $(DEST)
	sed -e 's|@LABEL@|$(LABEL)|g' -e 's|@EXECUTABLE@|$(EXECUTABLE)|g' -e 's|@LOG@|$(LOG)|g' \
		Resources/launchagent.plist > $(PLIST)
	launchctl bootstrap $(DOMAIN) $(PLIST)
	defaults write $(HOTKEYS) AppleSymbolicHotKeys -dict-add 60 '$(HOTKEY_F18)'
	$(ACTIVATE) -u
	@echo "installed $(DEST); grant Accessibility to switchlang if asked"

uninstall:
	launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null || true
	rm -f $(PLIST)
	rm -rf $(DEST)
	hidutil property --set '{"UserKeyMapping":[]}' >/dev/null
	defaults write $(HOTKEYS) AppleSymbolicHotKeys -dict-add 60 '$(HOTKEY_DEFAULT)'
	$(ACTIVATE) -u
	@echo "switchlang removed, Caps Lock remap and F18 shortcut dropped"

status:
	@launchctl print $(DOMAIN)/$(LABEL) 2>/dev/null | grep -E '^\s*(state|pid|last exit code) =' \
		|| echo "switchlang: not installed"

log:
	tail -f $(LOG)

run: build
	$(BIN)

clean:
	rm -rf build
