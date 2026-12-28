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
mkdir -p "$root/DEBIAN" "$root/usr/lib/all4one" "$root/usr/bin" "$root/usr/share/applications" "$root/usr/share/icons/hicolor/512x512/apps"
cp -r "$bundle/." "$root/usr/lib/all4one"
ln -s ../lib/all4one/all4one "$root/usr/bin/all4one"
cp "$here/all4one.desktop" "$root/usr/share/applications/com.nathanieluriri.all4one.desktop"
cp "$here/all4one.png" "$root/usr/share/icons/hicolor/512x512/apps/all4one.png"
cat > "$root/DEBIAN/control" <<CONTROL
Package: all4one
Version: $version
Architecture: amd64
Maintainer: nathanieluriri <nathanieluriri@users.noreply.github.com>
Section: text
Priority: optional
Installed-Size: $(du -sk "$root/usr" | cut -f1)
Depends: libgtk-3-0 | libgtk-3-0t64, libmpv2 | libmpv1, libstdc++6
Recommends: espeak-ng
Description: Reads every book, comic, paper and audiobook you own
 One library for ebooks, comics, PDFs and audiobooks. Books stay on this
 computer.
CONTROL
dpkg-deb --root-owner-group --build "$root" "$out/all4one_${version}_amd64.deb"

mkdir "$work/all4one"
cp -r "$bundle/." "$work/all4one"
tar -C "$work" -czf "$out/all4one-$version-linux-x64.tar.gz" all4one
