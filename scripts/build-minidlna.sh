#!/bin/bash
# Cross-compile static ReadyMedia (MiniDLNA 1.3.3) for WD My Book World Edition (White Light)
# Target: OX810SE (ARMv5TE / arm926ej-s), Linux 2.6.24.4, musl static non-PIE
# Static deps: zlib 1.4, libjpeg 9f, libexif 0.6.24, libid3tag 0.15.1b, sqlite 3.47.2,
#              libogg 1.3.5, libvorbis 1.3.7, flac 1.4.3, ffmpeg 6.1.2 (demuxers/parsers only)
set -euo pipefail

WORKDIR="${WORKDIR:-$(pwd)/work}"
SYSROOT="${SYSROOT:-$WORKDIR/sysroot}"
OUT="${OUT:-$(pwd)/out}"
TC_NAME="armv5l-linux-musleabi-cross"
T="armv5l-linux-musleabi"

mkdir -p "$WORKDIR/src" "$WORKDIR/build" "$SYSROOT/include/sys" "$SYSROOT/lib" "$OUT"

dl() {
    local f="$WORKDIR/src/$1" u="$2"
    [ -f "$f" ] || curl -fsSL -o "$f" "$u"
}

# 1. Toolchain
if [ ! -d "$WORKDIR/build/$TC_NAME" ]; then
    dl "${TC_NAME}.tgz" "https://musl.cc/${TC_NAME}.tgz"
    tar xzf "$WORKDIR/src/${TC_NAME}.tgz" -C "$WORKDIR/build"
fi
export PATH="$WORKDIR/build/$TC_NAME/bin:$PATH"

CF="-O2 -march=armv5te -mtune=arm926ej-s -mfloat-abi=soft -fno-PIE -I$SYSROOT/include"
LF="-L$SYSROOT/lib"

# 2. Download sources
dl zlib-1.4.tar.gz 'https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz'
dl jpegsrc.v9f.tar.gz 'https://www.ijg.org/files/jpegsrc.v9f.tar.gz'
dl libexif-0.6.24.tar.bz2 'https://github.com/libexif/libexif/releases/download/v0.6.24/libexif-0.6.24.tar.bz2'
dl libid3tag-0.15.1b.tar.gz 'https://downloads.sourceforge.net/project/mad/libid3tag/0.15.1b/libid3tag-0.15.1b.tar.gz'
dl sqlite-autoconf-3470200.tar.gz 'https://www.sqlite.org/2024/sqlite-autoconf-3470200.tar.gz'
dl libogg-1.3.5.tar.gz 'https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.gz'
dl libvorbis-1.3.7.tar.gz 'https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.gz'
dl flac-1.4.3.tar.xz 'https://downloads.xiph.org/releases/flac/flac-1.4.3.tar.xz'
dl ffmpeg-6.1.2.tar.xz 'https://ffmpeg.org/releases/ffmpeg-6.1.2.tar.xz'
dl minidlna-1.3.3.tar.gz 'https://downloads.sourceforge.net/project/minidlna/minidlna/1.3.3/minidlna-1.3.3.tar.gz'

B="$WORKDIR/build"
[ -d "$B/zlib-1.4" ] || tar xzf "$WORKDIR/src/zlib-1.4.tar.gz" -C "$B"
[ -d "$B/jpeg-9f" ] || tar xzf "$WORKDIR/src/jpegsrc.v9f.tar.gz" -C "$B"
[ -d "$B/libexif-0.6.24" ] || tar xjf "$WORKDIR/src/libexif-0.6.24.tar.bz2" -C "$B"
[ -d "$B/libid3tag-0.15.1b" ] || tar xzf "$WORKDIR/src/libid3tag-0.15.1b.tar.gz" -C "$B"
[ -d "$B/sqlite-autoconf-3470200" ] || tar xzf "$WORKDIR/src/sqlite-autoconf-3470200.tar.gz" -C "$B"
[ -d "$B/libogg-1.3.5" ] || tar xzf "$WORKDIR/src/libogg-1.3.5.tar.gz" -C "$B"
[ -d "$B/libvorbis-1.3.7" ] || tar xzf "$WORKDIR/src/libvorbis-1.3.7.tar.gz" -C "$B"
[ -d "$B/flac-1.4.3" ] || tar xJf "$WORKDIR/src/flac-1.4.3.tar.xz" -C "$B"
[ -d "$B/ffmpeg-6.1.2" ] || tar xJf "$WORKDIR/src/ffmpeg-6.1.2.tar.xz" -C "$B"
[ -d "$B/minidlna-1.3.3" ] || tar xzf "$WORKDIR/src/minidlna-1.3.3.tar.gz" -C "$B"

# 3. Build static deps into $SYSROOT
if [ ! -f "$SYSROOT/lib/libz.a" ]; then
    cd "$B/zlib-1.4"
    CC=$T-gcc AR=$T-ar RANLIB=$T-ranlib CFLAGS="$CF" ./configure --prefix="$SYSROOT" --static
    make -j2 libz.a && make install
fi

if [ ! -f "$SYSROOT/lib/libjpeg.a" ]; then
    cd "$B/jpeg-9f"
    ./configure --host=$T --prefix="$SYSROOT" --enable-static --disable-shared CC=$T-gcc CFLAGS="$CF" LDFLAGS="$LF"
    make -j2 libjpeg.la && make install-libLTLIBRARIES install-includeHEADERS
    cp jconfig.h "$SYSROOT/include/jconfig.h"
fi

if [ ! -f "$SYSROOT/lib/libexif.a" ]; then
    cd "$B/libexif-0.6.24"
    ./configure --host=$T --prefix="$SYSROOT" --enable-static --disable-shared --disable-nls --disable-docs CC=$T-gcc CFLAGS="$CF" LDFLAGS="$LF"
    make -j2 && make install
fi

if [ ! -f "$SYSROOT/lib/libid3tag.a" ]; then
    cd "$B/libid3tag-0.15.1b"
    cp "$B/libexif-0.6.24/config.sub" "$B/libexif-0.6.24/config.guess" .
    ./configure --host=$T --prefix="$SYSROOT" --enable-static --disable-shared CC=$T-gcc CFLAGS="$CF" LDFLAGS="$LF"
    make -j2 && make install
fi

if [ ! -f "$SYSROOT/lib/libsqlite3.a" ]; then
    cd "$B/sqlite-autoconf-3470200"
    ./configure --host=$T --prefix="$SYSROOT" --enable-static --disable-shared --disable-readline --disable-dynamic-extensions CC=$T-gcc CFLAGS="$CF -DSQLITE_OMIT_LOAD_EXTENSION=1" LDFLAGS="$LF"
    make -j2 libsqlite3.la && make install-libLTLIBRARIES install-includeHEADERS
fi

if [ ! -f "$SYSROOT/lib/libogg.a" ]; then
    cd "$B/libogg-1.3.5"
    ./configure --host=$T --prefix="$SYSROOT" --enable-static --disable-shared CC=$T-gcc CFLAGS="$CF" LDFLAGS="$LF"
    make -j2 && make install
fi

if [ ! -f "$SYSROOT/lib/libvorbisfile.a" ]; then
    cd "$B/libvorbis-1.3.7"
    ./configure --host=$T --prefix="$SYSROOT" --enable-static --disable-shared --with-ogg="$SYSROOT" CC=$T-gcc CFLAGS="$CF" LDFLAGS="$LF"
    make -j2 && make install
fi

if [ ! -f "$SYSROOT/lib/libFLAC.a" ]; then
    cd "$B/flac-1.4.3"
    ./configure --host=$T --prefix="$SYSROOT" --enable-static --disable-shared --disable-cpplibs --disable-programs --disable-examples --disable-doxygen-docs --disable-oggtest --with-ogg="$SYSROOT" CC=$T-gcc CFLAGS="$CF" LDFLAGS="$LF"
    make -j2 -C src/libFLAC && make -C src/libFLAC install && make -C include install
fi

if [ ! -f "$SYSROOT/lib/libavformat.a" ]; then
    cd "$B/ffmpeg-6.1.2"
    ./configure \
      --prefix="$SYSROOT" --enable-cross-compile --cross-prefix="${T}-" \
      --arch=arm --cpu=arm926ej-s --target-os=linux \
      --disable-armv6 --disable-armv6t2 --disable-vfp --disable-neon --disable-runtime-cpudetect \
      --enable-static --disable-shared --disable-debug --disable-doc --disable-programs \
      --disable-avdevice --disable-avfilter --disable-swscale --disable-swresample --disable-postproc \
      --disable-network --disable-encoders --disable-muxers --disable-decoders --disable-hwaccels \
      --disable-bsfs --disable-indevs --disable-outdevs --disable-protocols --enable-protocol=file \
      --enable-zlib --extra-cflags="$CF" --extra-ldflags="$LF"
    make -j2 && make install-libs install-headers
fi

# musl does not ship BSD sys/queue.h; copy the header-only macros from host
[ -f "$SYSROOT/include/sys/queue.h" ] || cp /usr/include/*/sys/queue.h "$SYSROOT/include/sys/queue.h" 2>/dev/null || cp /usr/include/sys/queue.h "$SYSROOT/include/sys/queue.h"

# 4. Build MiniDLNA 1.3.3
cd "$B/minidlna-1.3.3"
cat > config.h <<'EOF'
#define _GNU_SOURCE 1
#define DEFAULT_DB_PATH "/var/cache/minidlna"
#define DEFAULT_LOG_PATH "/var/log"
#define HAVE_ARPA_INET_H 1
#define HAVE_ASM_UNISTD_H 1
#define HAVE_CLOCK_GETTIME 1
#define HAVE_DECL_SEEK_HOLE 0
#define HAVE_DIRENT_H 1
#define HAVE_ENDIAN_H 1
#define HAVE_FCNTL_H 1
#define HAVE_FLAC 1
#define HAVE_FLAC_ALL_H 1
#define HAVE_FLAC_METADATA_H 1
#define HAVE_FORK 1
#define HAVE_GETHOSTNAME 1
#define HAVE_GETIFADDRS 1
#define HAVE_GETTIMEOFDAY 1
#define HAVE_ICONV 1
#define HAVE_ID3TAG_H 1
#define HAVE_INET_NTOA 1
#define HAVE_INOTIFY 1
#define HAVE_INOTIFY_INIT 1
#define HAVE_INTTYPES_H 1
#define HAVE_JPEGLIB_H 1
#define HAVE_LIBAVCODEC_AVCODEC_H 1
#define HAVE_LIBAVFORMAT_AVFORMAT_H 1
#define HAVE_LIBAVUTIL_AVUTIL_H 1
#define HAVE_LIBEXIF_EXIF_LOADER_H 1
#define HAVE_LIBPTHREAD 1
#define HAVE_LINUX_SENDFILE_API 1
#define HAVE_LOCALE_H 1
#define HAVE_MEMMOVE 1
#define HAVE_MEMSET 1
#define HAVE_MKDIR 1
#define HAVE_NETDB_H 1
#define HAVE_NETINET_IN_H 1
#define HAVE_NETLINK 1
#define HAVE_OGG_OGG_H 1
#define HAVE_POLL_H 1
#define HAVE_REALPATH 1
#define HAVE_SELECT 1
#define HAVE_SENDFILE 1
#define HAVE_SETLOCALE 1
#define HAVE_SOCKET 1
#define HAVE_SQLITE3_H 1
#define HAVE_SQLITE3_MALLOC 1
#define HAVE_SQLITE3_PREPARE_V2 1
#define HAVE_STDBOOL_H 1
#define HAVE_STDDEF_H 1
#define HAVE_STDINT_H 1
#define HAVE_STDIO_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRCASECMP 1
#define HAVE_STRCHR 1
#define HAVE_STRDUP 1
#define HAVE_STRERROR 1
#define HAVE_STRINGS_H 1
#define HAVE_STRING_H 1
#define HAVE_STRNCASECMP 1
#define HAVE_STRPBRK 1
#define HAVE_STRRCHR 1
#define HAVE_STRSTR 1
#define HAVE_STRTOL 1
#define HAVE_STRTOUL 1
#define HAVE_STRUCT_DIRENT_D_TYPE 1
#define HAVE_STRUCT_IP_MREQ 1
#define HAVE_STRUCT_IP_MREQN 1
#define HAVE_STRUCT_STAT_ST_BLOCKS 1
#define HAVE_ST_BLOCKS 1
#define HAVE_SYSCALL_H 1
#define HAVE_SYS_FILE_H 1
#define HAVE_SYS_INOTIFY_H 1
#define HAVE_SYS_IOCTL_H 1
#define HAVE_SYS_PARAM_H 1
#define HAVE_SYS_QUEUE_H 1
#define HAVE_SYS_SOCKET_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_SYSCALL_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_UNISTD_H 1
#define HAVE_VORBISFILE 1
#define HAVE_VORBIS_CODEC_H 1
#define HAVE_VORBIS_VORBISFILE_H 1
#define HAVE_WCHAR_H 1
#define HAVE_WORKING_FORK 1
#define HAVE__BOOL 1
#define ICONV_CONST
#define LSTAT_FOLLOWS_SLASHED_SYMLINK 1
#define OS_NAME "Linux"
#define OS_URL "http://www.kernel.org/"
#define OS_VERSION "2.6.24.4"
#define PACKAGE "minidlna"
#define PACKAGE_BUGREPORT ""
#define PACKAGE_NAME "MiniDLNA"
#define PACKAGE_STRING "MiniDLNA 1.3.3"
#define PACKAGE_TARNAME "minidlna"
#define PACKAGE_URL ""
#define PACKAGE_VERSION "1.3.3"
#define ROOTDEV_MANUFACTURER "Justin Maggard"
#define ROOTDEV_MANUFACTURERURL "http://minidlna.sourceforge.net/"
#define ROOTDEV_MODELDESCRIPTION "MiniDLNA on Linux"
#define ROOTDEV_MODELNAME "Windows Media Connect compatible (MiniDLNA)"
#define ROOTDEV_MODELURL "http://minidlna.sourceforge.net/"
#define SCANDIR_CONST 1
#define STDC_HEADERS 1
#define USE_DAEMON 1
#define VERSION "1.3.3"
EOF

SRCS="minidlna.c upnphttp.c upnpdescgen.c upnpsoap.c upnpreplyparse.c minixml.c clients.c getifaddr.c process.c upnpglobalvars.c options.c minissdp.c uuid.c upnpevents.c sql.c utils.c metadata.c scanner.c monitor.c tivo_utils.c tivo_beacon.c tivo_commands.c playlist.c image_utils.c albumart.c log.c containers.c avahi.c tagutils/tagutils.c select.c monitor_inotify.c"

$T-gcc \
  $CF -D_LARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64 -DHAVE_CONFIG_H -I. \
  $SRCS \
  -static -no-pie $LF \
  -lavformat -lavcodec -lavutil -lFLAC -lvorbisfile -lvorbis -logg -lsqlite3 -lid3tag -lexif -ljpeg -lz -lm -lpthread \
  -o "$OUT/minidlnad"

$T-strip "$OUT/minidlnad"
ls -lh "$OUT/minidlnad"
file "$OUT/minidlnad"
