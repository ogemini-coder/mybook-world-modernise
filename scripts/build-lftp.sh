#!/bin/bash
# Cross-compile static LFTP 4.9.3 (OpenSSL 3.5.10 + readline 8.2.13 + ncurses 6.5 + zlib 1.4)
# Target: WD My Book World Edition (White Light) - ARMv5TE, Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
SYSROOT="${SYSROOT:-$WORKDIR/sysroot}"
OUT="${OUT:-$(pwd)/out}"
LFTP_VER="4.9.3"
OPENSSL_VER="3.5.10"
NCURSES_VER="6.5"
READLINE_VER="8.2.13"
ZLIB_VER="1.4"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$SYSROOT/lib" "$SYSROOT/include" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

# 1. zlib
if [ ! -d "zlib-$ZLIB_VER" ]; then
    curl -fsSL -o "zlib-$ZLIB_VER.tar.gz" "https://github.com/madler/zlib/releases/download/v$ZLIB_VER/zlib-$ZLIB_VER.tar.gz"
    tar xzf "zlib-$ZLIB_VER.tar.gz"
fi
if [ ! -f "$SYSROOT/lib/libz.a" ]; then
    (cd "zlib-$ZLIB_VER" && make distclean >/dev/null 2>&1 || true
     CC="$T-gcc" AR="$T-ar" RANLIB="$T-ranlib" CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s" ./configure --prefix="$SYSROOT" --static
     make -j"$(nproc)" && make install)
fi

# 2. ncurses
if [ ! -d "ncurses-$NCURSES_VER" ]; then
    curl -fsSL -o "ncurses-$NCURSES_VER.tar.gz" "https://ftp.gnu.org/gnu/ncurses/ncurses-$NCURSES_VER.tar.gz"
    tar xzf "ncurses-$NCURSES_VER.tar.gz"
fi
if [ ! -f "$SYSROOT/lib/libncurses.a" ]; then
    (cd "ncurses-$NCURSES_VER" && make distclean >/dev/null 2>&1 || true
     CC="$T-gcc" CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s" ./configure \
       --host="$T" --prefix="$SYSROOT" --without-shared --with-normal \
       --without-debug --without-ada --without-cxx --without-cxx-binding \
       --without-manpages --without-progs --without-tests --disable-stripping --enable-widec=no \
       --with-default-terminfo-dir=/usr/share/terminfo \
       --with-fallbacks=xterm,xterm-256color,linux,vt100,vt220,screen,screen-256color,ansi
     make -j"$(nproc)" && make install.libs install.includes)
fi

# 3. readline
if [ ! -d "readline-$READLINE_VER" ]; then
    curl -fsSL -o "readline-$READLINE_VER.tar.gz" "https://ftp.gnu.org/gnu/readline/readline-$READLINE_VER.tar.gz"
    tar xzf "readline-$READLINE_VER.tar.gz"
fi
if [ ! -f "$SYSROOT/lib/libreadline.a" ]; then
    (cd "readline-$READLINE_VER" && make distclean >/dev/null 2>&1 || true
     CC="$T-gcc" CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -I$SYSROOT/include" \
       LDFLAGS="-L$SYSROOT/lib" bash_cv_wcwidth_broken=no \
       ./configure --host="$T" --prefix="$SYSROOT" --enable-static --disable-shared --with-curses
     make -j"$(nproc)" static && make install-static install-headers)
fi

# 4. OpenSSL
if [ ! -d "openssl-$OPENSSL_VER" ]; then
    curl -fsSL -o "openssl-$OPENSSL_VER.tar.gz" "https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VER/openssl-$OPENSSL_VER.tar.gz"
    tar xzf "openssl-$OPENSSL_VER.tar.gz"
fi
if [ ! -f "$SYSROOT/lib/libssl.a" ]; then
    (cd "openssl-$OPENSSL_VER" && make distclean >/dev/null 2>&1 || true
     ./Configure linux-armv4 --cross-compile-prefix="${T}-" --prefix="$SYSROOT" --openssldir=/etc/ssl \
       no-shared no-dso no-tests no-docs no-async no-engine no-legacy no-comp \
       -march=armv5te -mtune=arm926ej-s -O2 -DOPENSSL_NO_SECURE_MEMORY
     make -j"$(nproc)" build_libs && make install_dev)
fi

# 5. LFTP
if [ ! -d "lftp-$LFTP_VER" ]; then
    curl -fsSL -o "lftp-$LFTP_VER.tar.gz" "https://github.com/lavv17/lftp/releases/download/v$LFTP_VER/lftp-$LFTP_VER.tar.gz"
    tar xzf "lftp-$LFTP_VER.tar.gz"
fi
[ -f "cacert.pem" ] || curl -fsSL -o cacert.pem "https://curl.se/ca/cacert.pem"

cd "lftp-$LFTP_VER"
make distclean >/dev/null 2>&1 || true

export CC="$T-gcc" CXX="$T-g++" AR="$T-ar" RANLIB="$T-ranlib" STRIP="$T-strip"
export PKG_CONFIG_PATH="$SYSROOT/lib/pkgconfig" PKG_CONFIG_LIBDIR="$SYSROOT/lib/pkgconfig"
export CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -I$SYSROOT/include"
export CXXFLAGS="$CFLAGS" CPPFLAGS="-I$SYSROOT/include"
export LDFLAGS="-static -no-pie -L$SYSROOT/lib"
export LIBS="-lssl -lcrypto -lreadline -lncurses -lz -latomic"

./configure \
    --host="$T" \
    --prefix=/usr/local \
    --sysconfdir=/etc \
    --enable-static \
    --disable-shared \
    --disable-nls \
    --without-gnutls \
    --with-openssl="$SYSROOT" \
    --with-readline="$SYSROOT" \
    --with-zlib="$SYSROOT" \
    --without-expat \
    --without-libidn2 \
    --without-libresolv \
    --without-modules

make -j"$(nproc)" -C lib
make -j"$(nproc)" -C src lftp lftp_LDFLAGS="-all-static -no-pie -L$SYSROOT/lib"

cp src/lftp "$OUT/lftp"
$T-strip "$OUT/lftp"
cp "$WORKDIR/cacert.pem" "$OUT/cacert.pem"

if $T-objdump -d "$OUT/lftp" | grep -qE '0xffff0f60|__kuser_cmpxchg64'; then
    echo "WARNING: binary uses 64-bit kernel helpers (incompatible with Linux 2.6.24)" >&2
    exit 1
fi

ls -lh "$OUT/lftp" "$OUT/cacert.pem"
file "$OUT/lftp"
