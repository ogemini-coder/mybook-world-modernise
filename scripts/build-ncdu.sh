#!/bin/bash
# Cross-compile static ncdu 1.22 (with ncurses 6.5 compiled-in terminfo fallbacks)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
SYSROOT="${SYSROOT:-$WORKDIR/sysroot}"
OUT="${OUT:-$(pwd)/out}"
NCDU_VER="1.22"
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

# 1. ncurses with compiled-in terminfo fallbacks (no /usr/share/terminfo needed on NAS)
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

# 2. ncdu 1.22 (pure C branch)
if [ ! -d "ncdu-$NCDU_VER" ]; then
    curl -fsSL -o "ncdu-$NCDU_VER.tar.gz" "https://dev.yorhel.nl/download/ncdu-$NCDU_VER.tar.gz"
    tar xzf "ncdu-$NCDU_VER.tar.gz"
fi

cd "ncdu-$NCDU_VER"
make distclean >/dev/null 2>&1 || true

./configure \
  --host="$T" \
  --prefix=/usr/local \
  CC="$T-gcc" \
  CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE -I$SYSROOT/include -I$SYSROOT/include/ncurses" \
  LDFLAGS="-static -no-pie -L$SYSROOT/lib" \
  LIBS="-lncurses" \
  ac_cv_lib_ncursesw_initscr=no

make -j"$(nproc)"
cp ncdu "$OUT/ncdu"
"$T-strip" "$OUT/ncdu"
"$T-readelf" -l "$OUT/ncdu" | grep -i interp && { echo "ERROR: ncdu has PT_INTERP"; exit 1; } || true
"$T-objdump" -d "$OUT/ncdu" | grep -qi 'ffff0f60' && { echo "ERROR: ncdu uses kuser_cmpxchg64"; exit 1; } || true
ls -lh "$OUT/ncdu"
file "$OUT/ncdu"
