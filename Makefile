# Build, run and install Foorier on Linux, and build it for Android.
#
#   make                  release build into build/linux/x64/release/bundle/
#   make run [ARGS=...]   release build, then start it (ARGS="--demo --scene mine")
#   make dev              debug build with hot reload
#   make install          per-user install under ~/.local, no sudo
#   make uninstall        remove what make install put there
#   make tarball          release build packed as build/foorier-VERSION-linux-ARCH.tar.gz
#   make test             analysis, format check and all tests, flash safety included
#   make e2e              does the Linux build hear a tone through PipeWire?
#   make e2e-android SERIAL=emulator-5554   does the APK hear another app?
#   make speed            frames per second of every scene, full screen
#   make format           format the Dart code (120 columns)
#   make previews         redraw the gallery's pictures from the scenes
#   make icons            re-render the PNG icons from the SVG
#   make keystore         create the Android release key (once, back it up)
#   make apk              signed release APK for a phone (arm64)
#   make apks             signed release APKs, one per ABI, as releases ship them
#   make install-apk      put it on the phone over USB with adb
#   make check-libs       check that the build libraries are installed
#   make version          print the version from pubspec.yaml
#   make clean            flutter clean
#
# PREFIX=/usr/local (with sudo) installs system-wide; DESTDIR stages a
# package build.

APP_ID  := org.snonux.foorier
FLUTTER ?= flutter
DART    ?= dart
PREFIX  ?= $(HOME)/.local
ARGS    ?=
ADB     ?= adb
SERIAL  ?=

ARCH    := $(shell uname -m | sed -e 's/x86_64/x64/' -e 's/aarch64/arm64/')
BUNDLE  := build/linux/$(ARCH)/release/bundle
PKG     := linux/packaging
BINDIR  := $(PREFIX)/bin
LIBDIR  := $(PREFIX)/lib/foorier
APPSDIR := $(PREFIX)/share/applications
ICONDIR := $(PREFIX)/share/icons/hicolor
ICON_SIZES := 16 24 32 48 64 128 256 512

# The release key lives outside the repository: only an APK signed with the
# same key can update an installed one.
KEYSTORE ?= $(HOME)/.config/foorier/release.jks
KEYPROPS := android/key.properties
APK_ABI  ?= android-arm64
APK      := build/app/outputs/flutter-apk/app-release.apk

VERSION := $(shell sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
TARNAME := foorier-$(VERSION)-linux-$(ARCH)
DART_DIRS := lib test tool packages

.PHONY: all help version deps build run dev install uninstall _refresh tarball analyze format test e2e e2e-android \
	speed previews icons keystore need-key apk apks install-apk check-libs clean

all: build

help:
	@sed -n '2,/^$$/p' Makefile | sed -e '/^$$/d' -e 's/^# \{0,1\}//'

version:
	@echo $(VERSION)

deps:
	$(FLUTTER) pub get

build: deps check-libs
	$(FLUTTER) build linux --release

run: build
	$(BUNDLE)/foorier $(ARGS)

dev: deps check-libs
	$(FLUTTER) run -d linux

analyze: deps
	$(FLUTTER) analyze
	$(DART) format --output=none --set-exit-if-changed $(DART_DIRS)

format:
	$(DART) format $(DART_DIRS)

# flash_test.dart needs the real shaders, so it runs with Impeller.
test: analyze
	cd packages/audio_analysis && $(DART) test
	$(FLUTTER) test --enable-impeller

e2e:
	tool/e2e_linux.sh

e2e-android:
	@test -n "$(SERIAL)" || { echo "Pass the emulator: make e2e-android SERIAL=emulator-5554"; exit 1; }
	tool/android_player/build.sh
	tool/e2e_android.sh $(SERIAL)

# Eight seconds a scene, with a made-up song. size= is what was drawn.
speed: build
	XDG_DATA_HOME=$$(mktemp -d) $(BUNDLE)/foorier --demo --fullscreen --probe --scene bars --tour 8

previews:
	tool/make_previews.sh

icons:
	tool/make_icons.sh

# Needs a finished build but does not start one, so that
# `sudo make install PREFIX=/usr/local` never runs Flutter as root.
install:
	@test -x $(BUNDLE)/foorier || { echo "No release build yet: run make first."; exit 1; }
	rm -rf "$(DESTDIR)$(LIBDIR)"
	mkdir -p "$(DESTDIR)$(LIBDIR)" "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(APPSDIR)"
	cp -a $(BUNDLE)/. "$(DESTDIR)$(LIBDIR)/"
	ln -sfn "$(LIBDIR)/foorier" "$(DESTDIR)$(BINDIR)/foorier"
	$(PKG)/fill-desktop.sh "$(BINDIR)" < $(PKG)/$(APP_ID).desktop.in > "$(DESTDIR)$(APPSDIR)/$(APP_ID).desktop"
	install -Dm644 $(PKG)/$(APP_ID).svg "$(DESTDIR)$(ICONDIR)/scalable/apps/$(APP_ID).svg"
	for s in $(ICON_SIZES); do \
	  install -Dm644 $(PKG)/icons/$${s}.png "$(DESTDIR)$(ICONDIR)/$${s}x$${s}/apps/$(APP_ID).png" || exit 1; \
	done
	$(MAKE) --no-print-directory _refresh
	@echo "Installed. Foorier is in the app grid; $(BINDIR)/foorier starts it from a shell."

uninstall:
	rm -rf "$(DESTDIR)$(LIBDIR)"
	rm -f "$(DESTDIR)$(BINDIR)/foorier" "$(DESTDIR)$(APPSDIR)/$(APP_ID).desktop"
	rm -f "$(DESTDIR)$(ICONDIR)/scalable/apps/$(APP_ID).svg"
	for s in $(ICON_SIZES); do rm -f "$(DESTDIR)$(ICONDIR)/$${s}x$${s}/apps/$(APP_ID).png"; done
	$(MAKE) --no-print-directory _refresh
	@echo "Uninstalled. Your settings in ~/.local/share/$(APP_ID) are kept."

# Lets the desktop pick up the launcher and icon straight away. Skipped when
# staging into DESTDIR; a package does it itself. An icon cache is refreshed but
# never created: a stale one would later hide other apps' icons.
_refresh:
ifeq ($(DESTDIR),)
	@if command -v update-desktop-database >/dev/null; then update-desktop-database -q "$(APPSDIR)" || true; fi
	@if test -f "$(ICONDIR)/icon-theme.cache"; then gtk-update-icon-cache -qtf "$(ICONDIR)" || true; \
	 elif test -d "$(ICONDIR)"; then touch "$(ICONDIR)"; fi
endif

# One file to copy to another machine: unpack it and run ./install.sh, or start
# bundle/foorier where it is.
tarball: build
	rm -rf build/tarball
	mkdir -p build/tarball/$(TARNAME)/packaging
	cp -a $(BUNDLE) build/tarball/$(TARNAME)/bundle
	cp -a $(PKG)/icons $(PKG)/$(APP_ID).desktop.in $(PKG)/$(APP_ID).svg $(PKG)/fill-desktop.sh build/tarball/$(TARNAME)/packaging/
	install -m755 $(PKG)/install.sh build/tarball/$(TARNAME)/install.sh
	cp README.md CHANGELOG.md LICENSE build/tarball/$(TARNAME)/
	tar -C build/tarball -czf build/$(TARNAME).tar.gz $(TARNAME)
	@echo "Built build/$(TARNAME).tar.gz"

# Checked up front, so that a missing library names the package to install
# rather than ending in a CMake error.
check-libs:
	@command -v pkg-config >/dev/null || { echo "pkg-config is missing: sudo dnf install pkgconf-pkg-config"; exit 1; }
	@missing=; \
	pkg-config --exists 'gtk+-3.0' || missing="$$missing gtk3-devel/libgtk-3-dev"; \
	pkg-config --exists 'libpipewire-0.3' || missing="$$missing pipewire-devel/libpipewire-0.3-dev"; \
	if [ -n "$$missing" ]; then \
	  echo "Missing build libraries (Fedora/Debian package):$$missing"; \
	  echo "On Fedora: sudo dnf install gtk3-devel pipewire-devel"; exit 1; fi

# One release key, made once. The password is random and kept in
# android/key.properties (gitignored); back up both files together.
keystore:
	@test ! -f "$(KEYSTORE)" || { echo "$(KEYSTORE) exists already; not replacing a release key."; exit 1; }
	mkdir -p "$(dir $(KEYSTORE))"
	@pw=$$(openssl rand -hex 16) && \
	keytool -genkeypair -noprompt -keystore "$(KEYSTORE)" -storetype PKCS12 \
	  -alias foorier -keyalg RSA -keysize 4096 -validity 36500 \
	  -dname "CN=Foorier" -storepass "$$pw" -keypass "$$pw" && \
	chmod 600 "$(KEYSTORE)" && \
	printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=foorier\nkeyPassword=%s\n' "$(KEYSTORE)" "$$pw" "$$pw" > $(KEYPROPS) && \
	chmod 600 $(KEYPROPS)
	@echo "Release key in $(KEYSTORE), password in $(KEYPROPS)."
	@echo "Back both up: an APK signed with another key cannot update the installed app."

need-key:
	@test -f $(KEYPROPS) || { echo "No release key: run make keystore once (or restore $(KEYPROPS) and the keystore)."; exit 1; }

apk: need-key deps
	$(FLUTTER) build apk --release --target-platform $(APK_ABI)
	@echo "Built $(APK)"

# Flutter numbers each ABI * 1000 + the build number (1001, 2001, 4001), so
# F-Droid offers every phone its own.
apks: need-key deps
	$(FLUTTER) build apk --release --split-per-abi --target-platform android-arm,android-arm64,android-x64
	@ls build/app/outputs/flutter-apk/app-*-release.apk

install-apk:
	@test -f $(APK) || { echo "No APK yet: run make apk first."; exit 1; }
	$(ADB) install -r $(APK)

clean:
	$(FLUTTER) clean
