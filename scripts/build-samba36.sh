#!/bin/bash
# Cross-compile static Samba 3.6.25 (SMBv2) for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out/samba36}"
SAMBA_VER="3.6.25"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "samba-$SAMBA_VER" ]; then
    curl -fsSL -o "samba-$SAMBA_VER.tar.gz" "https://download.samba.org/pub/samba/stable/samba-$SAMBA_VER.tar.gz"
    tar xzf "samba-$SAMBA_VER.tar.gz"
fi

# Apply OpenWrt cross-compile fix for bug 5910 getaddrinfo check
cd "$WORKDIR/samba-$SAMBA_VER"
if grep -q 'cannot run test program while cross compiling' source3/configure; then
    curl -fsSL 'https://raw.githubusercontent.com/openwrt/openwrt/openwrt-19.07/package/network/services/samba36/patches/100-configure_fixes.patch' | patch -p1 --forward || true
fi

cd source3

export CC="$T-gcc"
export AR="$T-ar"
export RANLIB="$T-ranlib"
export STRIP="$T-strip"
export CFLAGS="-O2 -march=armv5te -mtune=arm926ej-s -fcommon -ffunction-sections -fdata-sections"
export LDFLAGS="-static -no-pie -Wl,--gc-sections -L./bin"

cat > config.cache <<'EOF'
ac_cv_lib_attr_getxattr=no
ac_cv_search_getxattr=no
ac_cv_file__proc_sys_kernel_core_pattern=yes
libreplace_cv_HAVE_C99_VSNPRINTF=yes
libreplace_cv_HAVE_GETADDRINFO=yes
libreplace_cv_HAVE_IFACE_IFCONF=yes
libreplace_cv_HAVE_IPV6=no
libreplace_cv_HAVE_IPV6_V6ONLY=no
LINUX_LFS_SUPPORT=yes
samba_cv_CC_NEGATIVE_ENUM_VALUES=yes
samba_cv_HAVE_GETTIMEOFDAY_TZ=yes
samba_cv_HAVE_IFACE_IFCONF=yes
samba_cv_HAVE_KERNEL_OPLOCKS_LINUX=yes
samba_cv_HAVE_SECURE_MKSTEMP=yes
samba_cv_HAVE_WRFILE_KEYTAB=no
samba_cv_USE_SETREUID=yes
samba_cv_USE_SETRESUID=yes
samba_cv_have_setreuid=yes
samba_cv_have_setresuid=yes
ac_cv_header_libunwind_h=no
ac_cv_header_zlib_h=no
samba_cv_zlib_1_2_3=no
ac_cv_path_PYTHON=
ac_cv_path_PYTHON_CONFIG=
EOF

./configure \
    --host=armv5l-unknown-linux-gnueabi \
    --cache-file=config.cache \
    --prefix=/usr \
    --sysconfdir=/etc \
    --localstatedir=/var \
    --with-configdir=/etc/samba \
    --with-privatedir=/etc/samba \
    --with-codepagedir=/etc/samba \
    --with-lockdir=/var/lock/samba \
    --with-piddir=/var/run \
    --with-logfilebase=/var/log/samba \
    --with-nmbdsocketdir=/var/run/nmbd \
    --disable-avahi \
    --disable-cups \
    --disable-iprint \
    --disable-external-libtalloc \
    --disable-external-libtdb \
    --disable-external-libtevent \
    --disable-pie \
    --disable-relro \
    --disable-swat \
    --disable-shared \
    --disable-shared-libs \
    --enable-static \
    --with-included-iniparser \
    --with-included-popt \
    --with-sendfile-support \
    --without-acl-support \
    --without-cluster-support \
    --without-ads \
    --without-krb5 \
    --without-ldap \
    --without-pam \
    --without-winbind \
    --without-libtdb \
    --without-libtalloc \
    --without-libnetapi \
    --without-libsmbclient \
    --without-libsmbsharemodes \
    --without-libtevent \
    --without-libaddns \
    --with-static-modules=pdb_smbpasswd,pdb_tdbsam,auth_sam,auth_unix,vfs_default

make -j"$(nproc)" DYNEXP= PICFLAG= MODULES= LDFLAGS="-static -no-pie -Wl,--gc-sections -L./bin" \
    bin/smbd bin/nmbd bin/smbpasswd bin/pdbedit bin/testparm

for b in smbd nmbd smbpasswd pdbedit testparm; do
    if $T-nm "bin/$b" | grep -qE '__kernel_cmpxchg64|__check_for_sync8_kernelhelper'; then
        echo "WARNING: $b uses 64-bit kernel helpers (incompatible with Linux 2.6.24)" >&2
        exit 1
    fi
    cp "bin/$b" "$OUT/$b"
    $T-strip "$OUT/$b"
done
cp ../codepages/lowcase.dat ../codepages/upcase.dat ../codepages/valid.dat "$OUT/"

ls -lh "$OUT"
file "$OUT/smbd"
