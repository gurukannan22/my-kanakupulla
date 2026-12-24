#!/usr/bin/env bash
# Builds the signed release APK and checks who signed it.
# Usage: tool/build_release.sh <version code> <version name>
# Needs android/key.properties. Writes build/release/kanakupulla.apk and signer.
set -euo pipefail
cd "$(dirname "$0")/.."
code=$1 name=$2

if [ ! -f android/key.properties ]; then
  echo 'android/key.properties is missing, so this would not be a real release.' >&2
  exit 1
fi

# 32- and 64-bit phones. x86 is only for emulators, and build.gradle.kts also leaves
# it out of the plugins' code.
flutter build apk --release --target-platform android-arm,android-arm64 \
  --build-number "$code" --build-name "$name"

mkdir -p build/release
apk=build/release/kanakupulla.apk
cp build/app/outputs/flutter-apk/app-release.apk "$apk"

tools=$(ls -d "${ANDROID_HOME:?}"/build-tools/* | sort -V | tail -1)
certs=$("$tools/apksigner" verify --print-certs "$apk")
if grep -q 'CN=Android Debug' <<<"$certs"; then
  echo 'The APK is signed with a debug key.' >&2
  exit 1
fi
# Every update must have the same signer, or phones refuse it.
sed -nE 's/.*certificate SHA-256 digest: ([0-9a-f]{64}).*/\1/p' <<<"$certs" |
  head -1 > build/release/signer
test -s build/release/signer

"$tools/aapt2" dump badging "$apk" | head -1 | tee build/release/badging
grep -q "name='com.kanakupulla.app' versionCode='$code' versionName='$name'" build/release/badging
ls -l "$apk"
