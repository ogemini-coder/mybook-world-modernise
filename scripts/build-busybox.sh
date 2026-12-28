#!/bin/bash
# Cross-compile static BusyBox 1.38.0 for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT="${OUT:-$(pwd)/out}"
BUSYBOX_VER="1.38.0"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR" "$OUT"
cd "$WORKDIR"

if [ ! -d "$TC_NAME" ]; then
    curl -fsSL -o "$TC_NAME.tgz" "https://musl.cc/$TC_NAME.tgz"
    tar xzf "$TC_NAME.tgz"
fi
export PATH="$WORKDIR/$TC_NAME/bin:$PATH"

if [ ! -d "busybox-$BUSYBOX_VER" ]; then
    curl -fsSL -o "busybox-$BUSYBOX_VER.tar.bz2" "https://busybox.net/downloads/busybox-$BUSYBOX_VER.tar.bz2"
    tar xjf "busybox-$BUSYBOX_VER.tar.bz2"
fi

cd "busybox-$BUSYBOX_VER"

# Linux 2.6.24 ARM lacks ppoll() (ENOSYS); fall back to poll() so top/vi/less/hexedit/ash work
if ! grep -q 'errno == ENOSYS' libbb/poll_with_signals.c; then
    python3 - <<'PY'
p = 'libbb/poll_with_signals.c'
s = open(p).read()
old = '	n = ppoll(pfd, 1, timeout >= 0 ? &tv : NULL, &orig_mask);
	sigprocmask2(SIG_SETMASK, &orig_mask);
	return n;'
new = '	n = ppoll(pfd, 1, timeout >= 0 ? &tv : NULL, &orig_mask);
	if (n < 0 && errno == ENOSYS) {
		sigprocmask2(SIG_SETMASK, &orig_mask);
		if (bb_got_signal)
			goto eintr;
		return poll(pfd, 1, timeout);
	}
	sigprocmask2(SIG_SETMASK, &orig_mask);
	return n;'
assert old in s, 'poll_with_signals.c pattern not found'
open(p, 'w').write(s.replace(old, new, 1))
PY
fi

make distclean >/dev/null 2>&1 || true
make defconfig

sed -i "s|^# CONFIG_STATIC is not set|CONFIG_STATIC=y|" .config
sed -i "s|^CONFIG_CROSS_COMPILER_PREFIX=.*|CONFIG_CROSS_COMPILER_PREFIX=\"${T}-\"|" .config
sed -i "s|^CONFIG_EXTRA_CFLAGS=.*|CONFIG_EXTRA_CFLAGS=\"-march=armv5te -mtune=arm926ej-s -O2\"|" .config
sed -i "s|^CONFIG_EXTRA_LDFLAGS=.*|CONFIG_EXTRA_LDFLAGS=\"-static -no-pie\"|" .config

# Disable applets/features incompatible with Linux 2.6.24, musl, or stock OpenSSL 0.9.8
# (FEATURE_WGET_OPENSSL spawns stock /usr/bin/openssl 0.9.8 on the NAS, breaking HTTPS)
for opt in CONFIG_TC CONFIG_FEATURE_UTMP CONFIG_FEATURE_WTMP CONFIG_SEEDRNG CONFIG_SHA1_HWACCEL CONFIG_SHA256_HWACCEL CONFIG_FEATURE_WGET_OPENSSL; do
    sed -i "s|^${opt}=y|# ${opt} is not set|" .config
done

make oldconfig </dev/null >/dev/null
make -j"$(nproc)"

cp busybox "$OUT/busybox"
$T-strip "$OUT/busybox"

if $T-objdump -d "$OUT/busybox" | grep -qE '0xffff0f60|__kuser_cmpxchg64'; then
    echo "WARNING: binary uses 64-bit kernel helpers (incompatible with Linux 2.6.24)" >&2
    exit 1
fi

ls -lh "$OUT/busybox"
file "$OUT/busybox"
