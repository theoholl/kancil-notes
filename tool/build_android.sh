#!/usr/bin/env bash
# Kancil, a free and open source note app.
# Copyright (C) 2026 The Kancil authors.
# SPDX-License-Identifier: GPL-3.0-or-later
# Licensed under the GNU General Public License, version 3 or (at your
# option) any later version. See LICENSE.
#
# Builds Kancil's release APK, or app bundle, in the same folder F-Droid's
# build server uses, so the paths Flutter writes into the APK match and
# F-Droid's build comes out byte for byte the same as ours.
#
#   tool/build_android.sh apk         -> build/app/outputs/flutter-apk/app-release.apk
#   tool/build_android.sh appbundle   -> build/app/outputs/bundle/release/app-release.aab
#
# The outputs are copied back under build/ in the checkout it was run from.
# Signing comes from the KANCIL_* environment variables (see
# android/app/build.gradle.kts); without them the debug key signs.
set -euo pipefail

target="${1:?usage: tool/build_android.sh apk|appbundle}"
source_dir="$(cd "$(dirname "$0")/.." && pwd)"
build_dir=/home/vagrant/build/org.kancil.kancil

if [[ "$source_dir" != "$build_dir" ]]; then
  sudo mkdir -p "$(dirname "$build_dir")"
  sudo chown "$(id -u):$(id -g)" /home/vagrant /home/vagrant/build
  rm -rf "$build_dir"
  # A clean copy: no build output or local settings from the checkout.
  mkdir -p "$build_dir"
  (cd "$source_dir" && git ls-files -z | tar --null -T - -cf -) | tar -xf - -C "$build_dir"
fi

cd "$build_dir"
# Dart packages go inside the build folder, as in F-Droid's recipe (so its
# scanner can check them). Plugins with native code, such as jni, are
# compiled from there, and their path ends up in the APK.
export PUB_CACHE="$build_dir/.pub-cache"
flutter pub get --enforce-lockfile
flutter build "$target" --release

if [[ "$source_dir" != "$build_dir" ]]; then
  mkdir -p "$source_dir/build/app/outputs"
  cp -r build/app/outputs/. "$source_dir/build/app/outputs/"
fi
