#!/bin/sh
# Makes a .deb and a .tar.gz from build/linux/x64/release/bundle.
# Usage: linux/packaging/package.sh VERSION OUT_DIR
set -e
version=$1
out=$2
here=$(dirname "$0")
bundle=$here/../../build/linux/x64/release/bundle
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

root=$work/deb
mkdir -p "$root/DEBIAN" "$root/usr/lib/one4all" "$root/usr/bin" "$root/usr/share/applications" "$root/usr/share/icons/hicolor/512x512/apps"
cp -r "$bundle/." "$root/usr/lib/one4all"
ln -s ../lib/one4all/one4all "$root/usr/bin/one4all"
cp "$here/one4all.desktop" "$root/usr/share/applications/com.nathanieluriri.all4one.desktop"
cp "$here/one4all.png" "$root/usr/share/icons/hicolor/512x512/apps/one4all.png"
cat > "$root/DEBIAN/control" <<CONTROL
Package: one4all
Version: $version
Architecture: amd64
Maintainer: nathanieluriri <nathanieluriri@users.noreply.github.com>
Section: text
Priority: optional
Installed-Size: $(du -sk "$root/usr" | cut -f1)
Depends: libgtk-3-0 | libgtk-3-0t64, libmpv2 | libmpv1, libstdc++6
Recommends: espeak-ng
Conflicts: all4one
Replaces: all4one
Description: Reads every book, comic, paper and audiobook you own
 One library for ebooks, comics, PDFs and audiobooks. Books stay on this
 computer.
CONTROL
dpkg-deb --root-owner-group --build "$root" "$out/one4all_${version}_amd64.deb"

mkdir "$work/one4all"
cp -r "$bundle/." "$work/one4all"
tar -C "$work" -czf "$out/one4all-$version-linux-x64.tar.gz" one4all
