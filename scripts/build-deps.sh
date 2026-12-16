#!/usr/bin/env bash
# Cross-build the third-party libraries Wine needs, for i386-apple-darwin, min 10.9.
# Only FreeType for now; add more (gnutls, sdl2, ...) here as the port progresses.
set -euo pipefail

: "${OSXCROSS_DIR:=$HOME/osxcross}"
: "${HOST:=i386-apple-darwin17}"
: "${DEPS_PREFIX:=$PWD/build/deps}"
: "${WORK_DIR:=$PWD/build/deps-src}"
: "${FREETYPE_VERSION:=2.13.3}"

export PATH="$OSXCROSS_DIR/target/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET=10.9
mkdir -p "$DEPS_PREFIX" "$WORK_DIR"

if [ ! -f "$DEPS_PREFIX/lib/pkgconfig/freetype2.pc" ]; then
  cd "$WORK_DIR"
  curl -fsSL --retry 3 -o freetype.tar.xz \
    "https://download.savannah.gnu.org/releases/freetype/freetype-${FREETYPE_VERSION}.tar.xz" ||
  curl -fsSL --retry 3 -o freetype.tar.xz \
    "https://sourceforge.net/projects/freetype/files/freetype2/${FREETYPE_VERSION}/freetype-${FREETYPE_VERSION}.tar.xz/download"
  rm -rf "freetype-${FREETYPE_VERSION}" && tar xf freetype.tar.xz
  cd "freetype-${FREETYPE_VERSION}"
  ./configure --host="$HOST" --prefix="$DEPS_PREFIX" \
    CC="$HOST-clang" AR="$HOST-ar" RANLIB="$HOST-ranlib" \
    CFLAGS="-O2 -mmacosx-version-min=10.9" LDFLAGS="-mmacosx-version-min=10.9 -Wl,-headerpad_max_install_names" \
    --enable-shared --disable-static \
    --with-zlib=no --with-bzip2=no --with-png=no --with-harfbuzz=no --with-brotli=no
  make -j"$(nproc)"
  make install
  # Wine dlopen()s FreeType by its install name; make it relative so the package can move.
  "$HOST-install_name_tool" -id @rpath/libfreetype.6.dylib "$DEPS_PREFIX/lib/libfreetype.6.dylib"
fi
echo "deps ready in $DEPS_PREFIX"
