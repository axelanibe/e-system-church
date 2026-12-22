#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
LOCK="$ROOT/third_party/ffmpeg/lock.json"
VERSION=$(python3 -c "import json;print(json.load(open('$LOCK'))['version'])")
URL=$(python3 -c "import json;print(json.load(open('$LOCK'))['source_url'])")
SIG=$(python3 -c "import json;print(json.load(open('$LOCK'))['signature_url'])")
SHA=$(python3 -c "import json;print(json.load(open('$LOCK'))['sha256'])")
FPR=$(python3 -c "import json;print(json.load(open('$LOCK'))['pgp_fingerprint'])")
WORK=${FFMPEG_WORK:-"$ROOT/.ffmpeg-build"}
OUT=${FFMPEG_OUT:-"$ROOT/packaging/ffmpeg-windows"}
rm -rf "$WORK" "$OUT"
mkdir -p "$WORK" "$OUT"
cd "$WORK"
curl -fsSL -o ffmpeg.tar.xz "$URL"
curl -fsSL -o ffmpeg.tar.xz.asc "$SIG"
echo "$SHA  ffmpeg.tar.xz" | sha256sum -c -
curl -fsSL https://ffmpeg.org/ffmpeg-devel.asc -o ffmpeg-devel.asc
export GNUPGHOME="$WORK/gnupg"
mkdir -p "$GNUPGHOME"
chmod 700 "$GNUPGHOME"
gpg --batch --import ffmpeg-devel.asc
gpg --batch --status-fd 1 --verify ffmpeg.tar.xz.asc ffmpeg.tar.xz > gpg-status.txt
grep -q "VALIDSIG $FPR" gpg-status.txt
tar -xJf ffmpeg.tar.xz
cd "ffmpeg-$VERSION"
export SOURCE_DATE_EPOCH=1763596800
# mingw-w64 11, Ubuntu 24.04, sans windows.graphics.capture.interop.h.
# Sans cet en-tête, configure désactive gfxcapture en silence.
INCLUDE="$ROOT/tools/build-ffmpeg/include"
# shellcheck disable=SC2046
./configure --prefix="$OUT" \
  --extra-cflags="-I$INCLUDE" --extra-cxxflags="-I$INCLUDE" \
  $(cat "$ROOT/third_party/ffmpeg/configure-flags.txt")
# Un composant demandé mais désactivé doit échouer ici, pas sur Windows.
for config in CONFIG_DDAGRAB_FILTER CONFIG_GFXCAPTURE_FILTER \
    CONFIG_OVERLAY_FILTER CONFIG_HWDOWNLOAD_FILTER CONFIG_H264_MF_ENCODER \
    CONFIG_RTMPS_PROTOCOL CONFIG_WRAPPED_AVFRAME_DECODER \
    CONFIG_TEE_MUXER CONFIG_FIFO_MUXER CONFIG_FLV_MUXER \
    CONFIG_PCM_U8_DECODER CONFIG_DSHOW_INDEV CONFIG_GDIGRAB_INDEV; do
  if ! grep -q "^$config=yes" ffbuild/config.mak; then
    echo "Composant FFmpeg absent après configure, $config" >&2
    grep -E "^(CONFIG_.*_(FILTER|ENCODER|PROTOCOL))=" ffbuild/config.mak >&2 || true
    exit 1
  fi
done
make -j"$(nproc)"
make install
# Runtime C++ requis par gfxcapture, llvm-mingw ou GCC mingw.
CXX=$(command -v x86_64-w64-mingw32-g++)
SYSROOT=$(CDPATH= cd -- "$(dirname -- "$CXX")/../x86_64-w64-mingw32" 2>/dev/null && pwd || echo /inexistant)
if [ -f "$SYSROOT/bin/libc++.dll" ]; then
  for dll in libc++.dll libunwind.dll; do
    if [ ! -f "$SYSROOT/bin/$dll" ]; then
      echo "Runtime llvm-mingw introuvable, $dll" >&2
      exit 1
    fi
    cp "$SYSROOT/bin/$dll" "$OUT/bin/"
  done
  TOOLCHAIN=$(CDPATH= cd -- "$SYSROOT/.." && pwd)
  cp "$TOOLCHAIN/LICENSE.TXT" "$OUT/LICENSE-llvm-mingw.txt"
  cp "$SYSROOT/share/mingw32/COPYING.MinGW-w64-runtime.txt" "$OUT/"
else
  for dll in libstdc++-6.dll libgcc_s_seh-1.dll libwinpthread-1.dll; do
    chemin=$("$CXX" -print-file-name="$dll")
    if [ ! -f "$chemin" ]; then
      echo "Runtime mingw introuvable, $dll, $chemin" >&2
      exit 1
    fi
    cp "$chemin" "$OUT/bin/"
  done
fi
cp COPYING.LGPLv2.1 LICENSE.md "$OUT/"
cp "$ROOT/third_party/ffmpeg/configure-flags.txt" "$OUT/"
cp "$ROOT/third_party/ffmpeg/lock.json" "$OUT/"
cp "$ROOT/third_party/ffmpeg/SOURCE-OFFER.md" "$OUT/"
cp "$ROOT/tools/build-ffmpeg/build.sh" "$OUT/"
# En-têtes et bibliothèques importation inutiles installateur.
rm -rf "$OUT/include" "$OUT/lib" "$OUT/share"
find "$OUT" -type f -exec sha256sum {} + | sort > "$OUT/SHA256SUMS.txt"
du -sh "$OUT"
find "$OUT" -type f -printf '%P %s\n' | sort
