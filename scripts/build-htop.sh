#!/bin/bash
# Cross-compile static htop 3.5.3 (with ncurses 6.5 compiled-in terminfo fallbacks)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
# Note: builds without HAVE_OPENAT so htop avoids O_PATH (Linux 2.6.39+) on kernel 2.6.24.4.
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
SYSROOT="${SYSROOT:-$WORKDIR/sysroot}"
OUT="${OUT:-$(pwd)/out}"
HTOP_VER="3.5.3"
NCURSES_VER="6.5"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$SYSROOT/lib" "$SYSROOT/include" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

# 1. ncurses with compiled-in terminfo fallbacks
if [ ! -d "ncurses-$NCURSES_VER" ]; then
    curl -fsSL -o "ncurses-$NCURSES_VER.tar.gz" "https://ftp.gnu.org/gnu/ncurses/ncurses-$NCURSES_VER.tar.gz"
    tar xzf "ncurses-$NCURSES_VER.tar.gz"
fi
if [ ! -f "$SYSROOT/lib/libncurses.a" ]; then
    (cd "ncurses-$NCURSES_VER" && make distclean >/dev/null 2>&1 || true
     CC="$T-gcc" CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE" ./configure \
       --host="$T" --prefix="$SYSROOT" --without-shared --with-normal \
       --without-debug --without-ada --without-cxx --without-cxx-binding \
       --without-manpages --without-progs --without-tests --disable-stripping --enable-widec=no \
       --with-default-terminfo-dir=/usr/share/terminfo \
       --with-fallbacks=xterm,xterm-256color,linux,vt100,vt220,screen,screen-256color,ansi
     make -j"$(nproc)" && make install.libs install.includes)
fi

# 2. htop 3.5.3
if [ ! -d "htop-$HTOP_VER" ]; then
    curl -fsSL -o "htop-$HTOP_VER.tar.xz" \
      "https://github.com/htop-dev/htop/releases/download/$HTOP_VER/htop-$HTOP_VER.tar.xz"
    tar xJf "htop-$HTOP_VER.tar.xz"
fi

cd "htop-$HTOP_VER"
make distclean >/dev/null 2>&1 || true

./configure \
  --host="$T" \
  --prefix=/usr/local \
  --enable-static \
  --disable-unicode \
  --disable-sensors \
  --disable-capabilities \
  --disable-hwloc \
  --disable-delayacct \
  --disable-pcp \
  ac_cv_func_openat=no \
  ac_cv_func_fstatat=no \
  ac_cv_func_faccessat=no \
  ac_cv_func_readlinkat=no \
  CC="$T-gcc" \
  CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE -I$SYSROOT/include -I$SYSROOT/include/ncurses" \
  LDFLAGS="-static -no-pie -L$SYSROOT/lib" \
  LIBS="-lncurses -lm"

make -j"$(nproc)"
cp htop "$OUT/htop"
"$T-strip" "$OUT/htop"
"$T-readelf" -l "$OUT/htop" | grep -i interp && { echo "ERROR: htop has PT_INTERP"; exit 1; } || true
"$T-objdump" -d "$OUT/htop" | grep -qi 'ffff0f60' && { echo "ERROR: htop uses kuser_cmpxchg64"; exit 1; } || true
ls -lh "$OUT/htop"
file "$OUT/htop"
