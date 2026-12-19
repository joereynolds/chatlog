APK_DIR := build/app/outputs/flutter-apk

.PHONY: linux apk mobile test screenshots

linux:
	flutter run -d linux

# Gradle 8.14 needs JDK 17-24; this machine's default is newer. Override with
# `make JAVA_HOME=... mobile` if nix isn't around.
apk mobile: export JAVA_HOME ?= $(shell nix build --no-link --print-out-paths nixpkgs#jdk17 2>/dev/null)/lib/openjdk

# Release APKs, one per ABI.
apk:
	flutter build apk --release --split-per-abi

# Build, then install the APK matching the connected phone's ABI (over adb).
# Not `flutter install`: that uninstalls the old version first, deleting the
# logs on the phone.
mobile: apk
	@abi=$$(adb shell getprop ro.product.cpu.abi | tr -d '\r'); \
	test -n "$$abi" || { echo "No device: plug the phone in with USB debugging on (adb devices)"; exit 1; }; \
	echo "Installing for $$abi"; \
	adb install -r $(APK_DIR)/app-$$abi-release.apk

test:
	flutter analyze
	flutter test
	flutter test integration_test -d linux

# The images in the README, from made-up logs.
screenshots:
	flutter test screenshots --update-goldens
