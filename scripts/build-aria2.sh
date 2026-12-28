#!/bin/bash
# Cross-compile static aria2 1.37.0 (aria2c) for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
# Prerequisites: run build-lftp.sh (OpenSSL 3.5.10 + zlib) and build-minidlna.sh (sqlite3) first
# to populate $WORKDIR/sysroot.
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out}"
SYSROOT="${SYSROOT:-$WORKDIR/sysroot}"
ARIA2_VER="1.37.0"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "aria2-$ARIA2_VER" ]; then
    curl -fsSL -o "aria2-$ARIA2_VER.tar.xz" \
      "https://github.com/aria2/aria2/releases/download/release-$ARIA2_VER/aria2-$ARIA2_VER.tar.xz"
    tar xJf "aria2-$ARIA2_VER.tar.xz"
fi

cd "aria2-$ARIA2_VER"

# Static OpenSSL 3 has no dynamic legacy.so provider; use aria2's built-in ARC4 for BitTorrent MSE
# and skip loading the OpenSSL 'legacy' provider while keeping 'default' for TLS 1.2/1.3 & hashing.
python3 - <<'PY'
p = 'src/Platform.cc'
txt = open(p).read()
old = '''  // RC4 is in the legacy provider.
  legacy_provider_ = OSSL_PROVIDER_load(nullptr, "legacy");
  if (!legacy_provider_) {
    throw DL_ABORT_EX("OSSL_PROVIDER_load 'legacy' failed.");
  }'''
if 'ifndef USE_INTERNAL_ARC4' not in txt and old in txt:
    txt = txt.replace(old, '#    ifndef USE_INTERNAL_ARC4
' + old + '
#    endif')
    open(p, 'w').write(txt)
PY

make distclean >/dev/null 2>&1 || true

PKG_CONFIG_LIBDIR="$SYSROOT/lib/pkgconfig" \
./configure \
  --host="$T" \
  --prefix=/usr/local \
  --enable-static \
  --disable-shared \
  --disable-nls \
  --disable-metalink \
  --disable-websocket \
  --with-openssl \
  --with-libz \
  --with-sqlite3 \
  --without-gnutls \
  --without-libgcrypt \
  --without-libnettle \
  --without-libgmp \
  --without-libcares \
  --without-libssh2 \
  --without-libxml2 \
  --without-libexpat \
  --with-ca-bundle=/etc/ssl/certs/cacert.pem \
  ARIA2_STATIC=yes \
  CC="$T-gcc" \
  CXX="$T-g++" \
  CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE -I$SYSROOT/include" \
  CXXFLAGS="-O2 -std=gnu++11 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE -DUSE_INTERNAL_ARC4=1 -I$SYSROOT/include" \
  LDFLAGS="-static -no-pie -L$SYSROOT/lib" \
  LIBS="-lssl -lcrypto -lz -lsqlite3 -lpthread -latomic"

# Ensure InternalARC4Encryptor is compiled instead of LibsslARC4Encryptor
sed -i 's/LibsslARC4Encryptor/InternalARC4Encryptor/g' src/Makefile

make -j"$(nproc)" -C src aria2c
cp src/aria2c "$OUT/aria2c"
"$T-strip" "$OUT/aria2c"
"$T-readelf" -l "$OUT/aria2c" | grep -i interp && { echo "ERROR: aria2c has PT_INTERP"; exit 1; } || true
"$T-objdump" -d "$OUT/aria2c" | grep -qi 'ffff0f60' && { echo "ERROR: aria2c uses kuser_cmpxchg64"; exit 1; } || true
ls -lh "$OUT/aria2c"
file "$OUT/aria2c"
