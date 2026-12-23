#!/usr/bin/env bash
# Build Wine as a 32-bit (i386) macOS host build for OS X 10.9 Mavericks.
# Steps: fetch source -> apply patches/ -> native tools build -> i386-apple-darwin cross build -> package.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
: "${WINE_REPO:=https://github.com/wine-mirror/wine}"
: "${WINE_REF:=wine-11.23}"
: "${OSXCROSS_DIR:=$HOME/osxcross}"
: "${HOST:=i386-apple-darwin17}"
: "${BUILD_DIR:=$ROOT/build}"
: "${DEPS_PREFIX:=$BUILD_DIR/deps}"
: "${JOBS:=$(nproc)}"
: "${EXTRA_CONFIGURE_ARGS:=}"

SRC="$BUILD_DIR/wine"
TOOLS="$BUILD_DIR/wine-tools"
OBJ="$BUILD_DIR/wine-i386"
STAGE="$BUILD_DIR/stage"
DIST="$ROOT/dist"
mkdir -p "$BUILD_DIR" "$DIST"

# Optional compiler cache (CI sets USE_CCACHE=1). Sources are cloned fresh on
# every run, so ignore file times and the build directory's absolute path.
CCACHE=
if [ -n "${USE_CCACHE:-}" ] && command -v ccache >/dev/null; then
  CCACHE=ccache
  export CCACHE_DIR="${CCACHE_DIR:-$ROOT/.ccache}"
  export CCACHE_BASEDIR="$BUILD_DIR"
  export CCACHE_NOHASHDIR=1
  export CCACHE_COMPILERCHECK=content
  export CCACHE_SLOPPINESS=include_file_mtime,include_file_ctime,time_macros,file_stat_matches
  export CCACHE_MAXSIZE="${CCACHE_MAXSIZE:-3G}"
  ccache --zero-stats >/dev/null
fi

log() { echo "::group::$*" 2>/dev/null || true; }
endlog() { echo "::endgroup::" 2>/dev/null || true; }

# 1. Source
log "Fetch $WINE_REF"
if [ ! -d "$SRC/.git" ]; then
  git clone --depth 1 --branch "$WINE_REF" "$WINE_REPO" "$SRC"
fi
git -C "$SRC" reset -q --hard && git -C "$SRC" clean -qfdx
endlog

# 2. Patches (applied in name order; see patches/README.md)
log "Apply patches"
shopt -s nullglob
patches=("$ROOT"/patches/*.patch)
for p in "${patches[@]}"; do
  echo "applying $(basename "$p")"
  git -C "$SRC" apply --index --whitespace=nowarn "$p"
done
if [ ${#patches[@]} -gt 0 ]; then
  ( cd "$SRC" && tools/make_requests && tools/make_specfiles && tools/make_makefiles && autoreconf -fi )
fi
endlog

# 3. Native build tools (winebuild, widl, wrc, ... must match the source version).
# sfnt2fon needs the host FreeType (libfreetype-dev) to build the bitmap fonts.
log "Native tools"
mkdir -p "$TOOLS"
( cd "$TOOLS" && "$SRC/configure" --enable-win64 --without-x --with-freetype --without-mingw \
    --disable-tests ${CCACHE:+CC="ccache gcc"} >config.out 2>&1 || { tail -50 config.out; exit 1; } )
# Wine 11.x has no __tools__ target; build the tool directories explicitly.
make -C "$TOOLS" -j"$JOBS" tools/all tools/widl/all tools/winebuild/all tools/winegcc/all \
  tools/wmc/all tools/wrc/all tools/sfnt2fon/all nls/all
endlog

# 4. i386-apple-darwin cross build
# FreeType ships in lib/ next to lib/wine; win32u.so and dwrite.so (in lib/wine/i386-unix) dlopen()
# it by name, so point the SONAME at that spot relative to the caller instead of a bare name.
# -Wunguarded-availability lists any AppKit/Metal call newer than 10.9 that has no runtime check.
# --without-opengl only turns off EGL in Wine 11.x; the Mac driver still builds CGL OpenGL.
log "Configure i386-apple-darwin"
export PATH="$OSXCROSS_DIR/target/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET=10.9
# winebuild runs "$HOST-as" without -arch (for Unix import libs), and osxcross's as then
# picks an unknown target triple. Wrap it so it always assembles for i386.
mkdir -p "$BUILD_DIR/bin"
cat > "$BUILD_DIR/bin/$HOST-as" <<WRAP
#!/bin/sh
exec "$OSXCROSS_DIR/target/bin/$HOST-as" -arch i386 "\$@"
WRAP
chmod +x "$BUILD_DIR/bin/$HOST-as"
export PATH="$BUILD_DIR/bin:$PATH"
# Keep configure away from the Linux host's libraries.
export PKG_CONFIG_LIBDIR="$DEPS_PREFIX/lib/pkgconfig"
export PKG_CONFIG_PATH=
# osxcross's $HOST-pkg-config wrapper ignores PKG_CONFIG_LIBDIR unless told otherwise.
export OSXCROSS_PKG_CONFIG_USE_NATIVE_VARIABLES=1
mkdir -p "$OBJ"
cd "$OBJ"
"$SRC/configure" \
  --host="$HOST" \
  --prefix=/usr/local \
  --with-wine-tools="$TOOLS" \
  --enable-archs=i386 \
  --disable-tests \
  --with-mingw \
  --without-opengl \
  --with-coreaudio \
  --without-vulkan \
  --without-x \
  --without-gstreamer \
  --without-sdl \
  --without-gnutls \
  --without-cups \
  --without-krb5 \
  --without-inotify \
  --without-pcap \
  --without-usb \
  --without-v4l2 \
  --without-pulse \
  --without-dbus \
  --without-udev \
  --without-unwind \
  FREETYPE_CFLAGS="-I$DEPS_PREFIX/include/freetype2" \
  FREETYPE_LIBS="-L$DEPS_PREFIX/lib -lfreetype" \
  ac_cv_lib_soname_freetype="@loader_path/../../libfreetype.6.dylib" \
  CC="${CCACHE:+ccache }$HOST-clang" \
  OBJC="${CCACHE:+ccache }$HOST-clang" \
  ${CCACHE:+i386_CC="ccache i686-w64-mingw32-gcc"} \
  CFLAGS="-O2 -g0 -mmacosx-version-min=10.9 -I$DEPS_PREFIX/include" \
  OBJCFLAGS="-O2 -g0 -mmacosx-version-min=10.9 -Wunguarded-availability" \
  LDFLAGS="-mmacosx-version-min=10.9 -L$DEPS_PREFIX/lib -Wl,-headerpad_max_install_names" \
  $EXTRA_CONFIGURE_ARGS
endlog

log "Build"
make -j"$JOBS"
endlog

# 5. Package
log "Package"
rm -rf "$STAGE"
make install DESTDIR="$STAGE"
cp -a "$DEPS_PREFIX"/lib/*.dylib "$STAGE/usr/local/lib/" 2>/dev/null || true
version="$(cd "$SRC" && git describe --tags 2>/dev/null || echo "$WINE_REF")"
name="${version}-mavericks-i386"
tar -C "$STAGE/usr/local" -cJf "$DIST/$name.tar.xz" .
( cd "$DIST" && sha256sum "$name.tar.xz" > "$name.tar.xz.sha256" )
echo "built $DIST/$name.tar.xz"
endlog
