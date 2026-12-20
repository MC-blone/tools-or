#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the optional OnAir SDR codecs for Android arm64-v8a (bionic) with the
# Android NDK. All sources are fetched from their public repositories at pinned
# commits/tags. See README.md for the list and the required local tools.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NDK="${ANDROID_NDK_HOME:-$ROOT/android-ndk-r27c}"
TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/linux-x86_64"
API=28
JOBS="$(nproc)"
CC="$TOOLCHAIN/bin/aarch64-linux-android${API}-clang"
CXX="$TOOLCHAIN/bin/aarch64-linux-android${API}-clang++"
AR="$TOOLCHAIN/bin/llvm-ar"
RANLIB="$TOOLCHAIN/bin/llvm-ranlib"
NM="$TOOLCHAIN/bin/llvm-nm"
STRIP="$TOOLCHAIN/bin/llvm-strip"
PAGE="-Wl,-z,max-page-size=16384"

WORK="$ROOT/.build"
SRC="$WORK/src"
BLD="$WORK/build"
DL="$WORK/downloads"
OUT="$ROOT/out"

# Pinned upstream sources.
MBELIB_NEO_COMMIT=4fd42bd0fe379c4cbef8ab7b5a8b6a06c5e11385
FDKAAC_COMMIT=ec82feb39662ac77e24ee9b324d5962e91bc79c5
MBELIB_COMMIT=34adf9f054bc5650ace162a4917dcbc2cfa6102e
NRSC5_COMMIT=c88a859cb51822736993ec15de473b915a811c2d
AC4_COMMIT=ca7733f4519f4fdf395cacdf2a793f0fbaaa61ff

log() { printf '\n==> %s\n' "$*"; }

fetch() { # url file
  local url="$1" file="$2"
  if [ ! -s "$file" ]; then
    curl -fsSL --retry 5 --retry-delay 3 --connect-timeout 30 -o "$file" "$url"
  fi
}

unpack() { # archive directory
  local archive="$1" dest="$2"
  rm -rf "$dest"
  mkdir -p "$dest"
  case "$archive" in
    *.tar.xz) tar xJf "$archive" -C "$dest" --strip-components=1 ;;
    *)        tar xzf "$archive" -C "$dest" --strip-components=1 ;;
  esac
}

cmake_android() { # source build [extra cmake args...]
  local src="$1" build="$2"; shift 2
  cmake -S "$src" -B "$build" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM="android-$API" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_SHARED_LINKER_FLAGS="$PAGE" \
    -DCMAKE_MODULE_LINKER_FLAGS="$PAGE" \
    -DCMAKE_EXE_LINKER_FLAGS="$PAGE" \
    "$@"
}

copy_license() { # source destination-name
  local src="$1" name="$2"
  if [ -f "$src" ]; then cp "$src" "$OUT/licenses/$name"; fi
}

rm -rf "$WORK" "$OUT"
mkdir -p "$SRC" "$BLD" "$DL" "$OUT/licenses"

log "Fetching sources"
fetch "https://github.com/arancormonk/mbelib-neo/archive/${MBELIB_NEO_COMMIT}.tar.gz" "$DL/mbelib-neo.tar.gz"
fetch "https://github.com/knik0/faad2/archive/refs/tags/2.11.2.tar.gz" "$DL/faad2.tar.gz"
fetch "https://github.com/mstorsjo/fdk-aac/archive/${FDKAAC_COMMIT}.tar.gz" "$DL/fdk-aac.tar.gz"
fetch "https://github.com/lwvmobile/mbelib/archive/${MBELIB_COMMIT}.tar.gz" "$DL/mbelib.tar.gz"
fetch "https://github.com/drowe67/codec2/archive/refs/tags/1.2.0.tar.gz" "$DL/codec2.tar.gz"
fetch "https://github.com/theori-io/nrsc5/archive/${NRSC5_COMMIT}.tar.gz" "$DL/nrsc5.tar.gz"
fetch "https://github.com/Felbs/ac4-decoder/archive/${AC4_COMMIT}.tar.gz" "$DL/ac4.tar.gz"
fetch "https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz" "$DL/lame.tar.gz"
fetch "https://ffmpeg.org/releases/ffmpeg-7.1.2.tar.xz" "$DL/ffmpeg.tar.xz"

unpack "$DL/mbelib-neo.tar.gz" "$SRC/mbelib-neo"
unpack "$DL/faad2.tar.gz" "$SRC/faad2"
unpack "$DL/fdk-aac.tar.gz" "$SRC/fdk-aac"
unpack "$DL/mbelib.tar.gz" "$SRC/mbelib"
unpack "$DL/codec2.tar.gz" "$SRC/codec2"
unpack "$DL/nrsc5.tar.gz" "$SRC/nrsc5"
unpack "$DL/ac4.tar.gz" "$SRC/ac4"
unpack "$DL/lame.tar.gz" "$SRC/lame"
unpack "$DL/ffmpeg.tar.xz" "$SRC/ffmpeg"
cp -a "$SRC/faad2" "$SRC/faad2-hdc"

log "Building mbelib (libmbe.so)"
cmake_android "$SRC/mbelib" "$BLD/mbelib" -DBUILD_SHARED_LIBS=ON
cmake --build "$BLD/mbelib" --target mbe-shared -j "$JOBS"
cp -L "$BLD/mbelib/libmbe.so" "$OUT/libmbe.so"

log "Building FAAD2 (libfaad.so)"
cmake_android "$SRC/faad2" "$BLD/faad2" -DBUILD_SHARED_LIBS=ON -DFAAD_BUILD_CLI=OFF
cmake --build "$BLD/faad2" --target faad -j "$JOBS"
cp -L "$BLD/faad2/libfaad.so" "$OUT/libfaad.so"

log "Building codec2 (libcodec2.so)"
cmake_android "$SRC/codec2" "$BLD/codec2" -DBUILD_SHARED_LIBS=ON -DUNITTEST=OFF
cmake --build "$BLD/codec2" --target codec2 -j "$JOBS"
cp -L "$BLD/codec2/src/libcodec2.so" "$OUT/libcodec2.so"

log "Building fdk-aac (libfdk-aac.so)"
# fdk-aac's CMake forces LINKER_LANGUAGE C.  That makes CMake use its own
# implicit C++ libraries (-lc++, the shared one) instead of the value below.
# Use the normal C++ linker, then link libc++_static + libc++abi explicitly so
# the library does not need libc++_shared.so on the phone.
sed -i 's/  LINKER_LANGUAGE C)/  LINKER_LANGUAGE CXX)/' "$SRC/fdk-aac/CMakeLists.txt"
cmake_android "$SRC/fdk-aac" "$BLD/fdk-aac" \
  -DANDROID_STL=c++_static -DBUILD_SHARED_LIBS=ON -DBUILD_PROGRAMS=OFF \
  "-DCMAKE_CXX_STANDARD_LIBRARIES=-Wl,-Bstatic -lc++_static -lc++abi -Wl,-Bdynamic -lm -ldl -latomic"
cmake --build "$BLD/fdk-aac" --target fdk-aac -j "$JOBS"
cp -L "$BLD/fdk-aac/libfdk-aac.so" "$OUT/libfdk-aac.so"

log "Building LAME (libmp3lame.so)"
cd "$SRC/lame"
# LAME 3.100's export list still names lame_init_old, which its own header
# removes from the public API; modern ld/lld refuses to link. Drop that symbol.
sed -i '/^lame_init_old$/d' include/libmp3lame.sym
./configure --host=aarch64-linux-android --disable-dependency-tracking \
  --prefix="$BLD/lame-install" \
  CC="$CC" AR="$AR" RANLIB="$RANLIB" NM="$NM" STRIP="$STRIP" \
  CFLAGS="-O2 -fPIC" LDFLAGS="$PAGE" \
  --enable-shared --disable-static --disable-frontend --with-pic
make -j "$JOBS"
cp -L libmp3lame/.libs/libmp3lame.so "$OUT/libmp3lame.so"
cd "$ROOT"

log "Building FAAD2 with the nrsc5 HDC patch (libfaad_hdc.so)"
cd "$SRC/faad2-hdc"
patch -p1 --batch < "$ROOT/patches/faad2-hdc-support.patch"
cmake_android "$SRC/faad2-hdc" "$BLD/faad2-hdc" -DBUILD_SHARED_LIBS=ON -DFAAD_BUILD_CLI=OFF
cmake --build "$BLD/faad2-hdc" --target faad_hdc -j "$JOBS"
cp -L "$BLD/faad2-hdc/libfaad_hdc.so" "$OUT/libfaad_hdc.so"
cd "$ROOT"

log "Building FFmpeg 7.1.2 with AVS+ (CAVS) support"
cd "$SRC/ffmpeg"
patch -p2 --batch < "$ROOT/patches/ffmpeg-cavs-dra.patch"
# The AVS+ source has one global function without a prototype; make it
# file-local so FFmpeg's -Werror=missing-prototypes accepts it.
sed -i 's/void init_crop_table()/static void init_crop_table(void)/' libavcodec/libcavs.c
mkdir -p "$BLD/ffmpeg"
cd "$BLD/ffmpeg"
"$SRC/ffmpeg/configure" \
  --prefix="$BLD/ffmpeg-install" \
  --target-os=android --arch=aarch64 --enable-cross-compile \
  --cc="$CC" --cxx="$CXX" --ar="$AR" --ranlib="$RANLIB" --nm="$NM" --strip="$STRIP" \
  --extra-cflags="-O2 -fPIC" --extra-ldflags="$PAGE" \
  --enable-shared --disable-static --enable-pic \
  --disable-programs --disable-doc --disable-debug --disable-autodetect \
  --disable-avdevice --disable-avfilter --disable-avformat --disable-swscale --disable-network \
  --disable-everything --enable-decoder=cavs --enable-parser=cavsvideo
grep -q '^#define CONFIG_CAVS_DECODER 1' config_components.h
make -j "$JOBS"
make install
cp -L "$BLD/ffmpeg-install/lib/libavcodec.so" "$OUT/libavcodec.so"
cp -L "$BLD/ffmpeg-install/lib/libavutil.so" "$OUT/libavutil.so"
cp -L "$BLD/ffmpeg-install/lib/libswresample.so" "$OUT/libswresample.so"
cd "$ROOT"

log "Building DRA+ add-on (libonair_dra.so)"
python3 "$ROOT/third_party/onair/extract_dra.py" \
  "$ROOT/patches/ffmpeg-cavs-dra.patch" "$BLD/dra-src"
cmake_android "$ROOT/third_party/onair/dra" "$BLD/dra" -DDRA_SRC="$BLD/dra-src"
cmake --build "$BLD/dra" --target onair_dra -j "$JOBS"
cp -L "$BLD/dra/libonair_dra.so" "$OUT/libonair_dra.so"

log "Building libac4dec (libac4dec.so)"
make -C "$SRC/ac4/c" clean >/dev/null 2>&1 || true
make -C "$SRC/ac4/c" -j "$JOBS" CC="$CC" AR="$AR" LDLIBS="-lm $PAGE" libac4dec.so
cp -L "$SRC/ac4/c/libac4dec.so" "$OUT/libac4dec.so"

log "Building mbelib-neo and the five voice codec plug-ins"
cmake_android "$SRC/mbelib-neo" "$BLD/mbelib-neo" \
  -DMBELIB_BUILD_TESTS=OFF -DMBELIB_BUILD_EXAMPLES=OFF \
  -DMBELIB_WARNINGS_AS_ERRORS=OFF -DMBELIB_ENABLE_HARDENING=OFF
cmake --build "$BLD/mbelib-neo" --target mbe-shared mbe-static -j "$JOBS"
cp -L "$BLD/mbelib-neo/libmbe-neo.so" "$OUT/libmbe-neo.so"

MBE_STATIC="$(find "$BLD/mbelib-neo" -name 'libmbe-neo.a' | head -n 1)"
VERSION_H="$(find "$BLD/mbelib-neo" -name version.h -path '*mbelib-neo*' | head -n 1)"
[ -n "$MBE_STATIC" ] && [ -n "$VERSION_H" ]
GENINC="$(dirname "$(dirname "$VERSION_H")")"
for id in tetra ambe2 ambe imbe ysf; do
  UPPER="$(echo "$id" | tr '[:lower:]' '[:upper:]')"
  "$CC" -shared -fPIC -O2 -DMBE_STATIC=1 -DCODEC_"$UPPER" \
    -I "$SRC/mbelib-neo/include" -I "$GENINC" \
    "$ROOT/third_party/onair/onair_codec_wrapper.c" "$MBE_STATIC" \
    -lm "$PAGE" -Wl,--exclude-libs,ALL -o "$OUT/onair-codec-$id.so"
done

log "Collecting licences"
copy_license "$SRC/faad2/COPYING" "faad2-COPYING"
copy_license "$SRC/lame/COPYING" "lame-COPYING"
copy_license "$SRC/lame/LICENSE" "lame-LICENSE"
copy_license "$SRC/fdk-aac/NOTICE" "fdk-aac-NOTICE"
copy_license "$SRC/mbelib/COPYRIGHT" "mbelib-COPYRIGHT"
copy_license "$SRC/codec2/COPYING" "codec2-COPYING"
copy_license "$SRC/mbelib-neo/LICENSE" "mbelib-neo-LICENSE"
copy_license "$SRC/ac4/LICENSE" "ac4-decoder-LICENSE"
copy_license "$SRC/ac4/NOTICE" "ac4-decoder-NOTICE"
copy_license "$SRC/nrsc5/LICENSE" "nrsc5-LICENSE"
copy_license "$SRC/ffmpeg/COPYING.LGPLv2.1" "ffmpeg-COPYING.LGPLv2.1"
copy_license "$SRC/ffmpeg/COPYING.LGPLv3" "ffmpeg-COPYING.LGPLv3"
copy_license "$SRC/ffmpeg/LICENSE.md" "ffmpeg-LICENSE.md"
copy_license "$ROOT/third_party/onair/LICENSE" "onair-plugin-wrapper-GPL-3.0"
if [ -d "$SRC/mbelib-neo/LICENSES" ]; then
  cp -a "$SRC/mbelib-neo/LICENSES" "$OUT/licenses/mbelib-neo-LICENSES"
fi

cat > "$OUT/README.txt" <<'TXT'
tools-or - optional OnAir SDR codecs for Android arm64-v8a
===========================================================

These are Android (bionic) ELF64 AArch64 shared libraries built with the
Android NDK r27c, API 28, with 16 KB page alignment. Import them in OnAir SDR:
Settings > Codecs > Import .so or .zip. The .so files are at the top of the
zip; README.txt, SHA256SUMS and licenses/ are ignored by the importer.

Files
-----
libmbe.so                  mbelib (lwvmobile), DMR/P25/NXDN/dPMR/D-STAR voice
libmbe-neo.so              mbelib-neo, same modes (use one of the two)
libfaad.so                 FAAD2 2.11.2, DAB+ HE-AAC
libfaad_hdc.so             FAAD2 2.11.2 + nrsc5 HDC patch, HD Radio sound
libmp3lame.so              LAME 3.100, MP3 recording
libfdk-aac.so              fdk-aac, xHE-AAC for DRM
libcodec2.so               codec2 1.2.0, FreeDV and M17 speech
libonair_dra.so            DRA+ add-on, CDR sound
libac4dec.so               libac4dec, ATSC 3.0 AC-4 sound
libavcodec.so              FFmpeg 7.1.2 + CAVS/AVS+ patch
libavutil.so               FFmpeg 7.1.2
libswresample.so            FFmpeg 7.1.2
onair-codec-ambe.so        D-STAR AMBE plug-in
onair-codec-ambe2.so       DMR/NXDN/dPMR AMBE+2 plug-in
onair-codec-imbe.so        P25 phase 1 IMBE plug-in
onair-codec-tetra.so       TETRA voice plug-in
onair-codec-ysf.so         Yaesu System Fusion plug-in

Notes
-----
- AC-4 is handled by libac4dec (OnAir prefers it). DRA/CDR sound is handled
  by libonair_dra. The FFmpeg libraries here are built for the AVS+ picture
  add-on and expose the patched "cavs" decoder; they do not contain an AC-4
  decoder or an FFmpeg DRA decoder.
- libmbe and libmbe-neo are alternatives. Do not install both unless you know
  which one OnAir will choose.
- These codecs may be covered by patents in your country. Check the rules
  where you live. OnAir never decrypts encrypted traffic.
- Source versions and licences are pinned in the repository's workflow and
  build script; licence texts are in licenses/.
TXT

log "Hashing and packaging"
(cd "$OUT" && sha256sum *.so > SHA256SUMS)
rm -f "$OUT/tools-or-android-arm64.zip"
(cd "$OUT" && zip -9 -r -q tools-or-android-arm64.zip *.so README.txt SHA256SUMS licenses)
ls -lh "$OUT"
