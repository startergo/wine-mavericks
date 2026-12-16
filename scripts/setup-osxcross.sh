#!/usr/bin/env bash
# Build an osxcross toolchain (clang + cctools/ld64) that can target
# i386-apple-darwin with the macOS 10.13 SDK, the last SDK with i386 libraries.
set -euo pipefail

: "${OSXCROSS_DIR:=$HOME/osxcross}"
: "${OSXCROSS_REV:=b33c43447090a204d16faa54b0cbeccd063b8c5c}"
: "${SDK_VERSION:=10.13}"
: "${SDK_URL:=https://github.com/phracker/MacOSX-SDKs/releases/download/11.3/MacOSX${SDK_VERSION}.sdk.tar.xz}"
: "${SDK_SHA256:=}"

if [ -x "$OSXCROSS_DIR/target/bin/i386-apple-darwin17-clang" ]; then
  echo "osxcross already present in $OSXCROSS_DIR"
  exit 0
fi

rm -rf "$OSXCROSS_DIR"
git clone https://github.com/tpoechtrager/osxcross "$OSXCROSS_DIR"
git -C "$OSXCROSS_DIR" checkout -q "$OSXCROSS_REV"

sdk_tar="$OSXCROSS_DIR/tarballs/MacOSX${SDK_VERSION}.sdk.tar.xz"
curl -fsSL --retry 3 -o "$sdk_tar" "$SDK_URL"
if [ -n "$SDK_SHA256" ]; then
  echo "$SDK_SHA256  $sdk_tar" | sha256sum -c -
fi

# The phracker 10.13 SDK has no libc++ headers (usr/include/c++/v1), and the osxcross
# wrapper refuses every compile without them. Add the host LLVM's copy (libc++-dev).
: "${LIBCXX_HEADERS:=$(ls -d /usr/lib/llvm-*/include/c++/v1 2>/dev/null | sort -V | tail -1)}"
if [ -z "$LIBCXX_HEADERS" ] || [ ! -d "$LIBCXX_HEADERS" ]; then
  echo "libc++ headers not found; install libc++-dev" >&2
  exit 1
fi
tmp="$(mktemp -d)"
tar -C "$tmp" -xf "$sdk_tar"
sdk_dir="$tmp/MacOSX${SDK_VERSION}.sdk"
if [ ! -d "$sdk_dir/usr/include/c++/v1" ]; then
  mkdir -p "$sdk_dir/usr/include/c++"
  cp -a "$LIBCXX_HEADERS" "$sdk_dir/usr/include/c++/v1"
  tar -C "$tmp" -cJf "$sdk_tar" "MacOSX${SDK_VERSION}.sdk"
fi
rm -rf "$tmp"

cd "$OSXCROSS_DIR"
# i386 needs the classic (pre-10.14) SDK; 10.9 is the deployment floor we build for.
UNATTENDED=1 SDK_VERSION="$SDK_VERSION" OSX_VERSION_MIN=10.9 ./build.sh
ls target/bin | grep -E '^i386-apple-darwin.*-clang$'
