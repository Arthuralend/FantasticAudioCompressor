#!/usr/bin/env bash
# Builds a compact, audio-focused ffmpeg into ffmpeg-bin/ffmpeg.
# Encoders: libopus, libmp3lame (LAME), libvorbis, AAC (Apple AudioToolbox + native), FLAC, ALAC, PCM.
# All demuxers/decoders are kept so any input format can be read.
# macOS requirements:  brew install opus lame libvorbis pkgconf
set -euo pipefail
cd "$(dirname "$0")/.."

FFMPEG_VERSION="${FFMPEG_VERSION:-7.1.1}"
ROOT="$PWD"
SRC="$ROOT/ffmpeg-src/ffmpeg-$FFMPEG_VERSION"
OUT="$ROOT/ffmpeg-bin"

if [ ! -d "$SRC" ]; then
  mkdir -p ffmpeg-src
  git -c advice.detachedHead=false clone --depth 1 --branch "n$FFMPEG_VERSION" https://github.com/FFmpeg/FFmpeg.git "$SRC"
fi

EXTRA_CFLAGS="" ; EXTRA_LDFLAGS=""
if command -v brew >/dev/null; then
  BREW="$(brew --prefix)"
  EXTRA_CFLAGS="-I$BREW/include"
  EXTRA_LDFLAGS="-L$BREW/lib"
  export PKG_CONFIG_PATH="$BREW/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
fi
if [ "$(uname)" = "Darwin" ]; then
  export MACOSX_DEPLOYMENT_TARGET=13.0
  EXTRA_CFLAGS="$EXTRA_CFLAGS -mmacosx-version-min=13.0"
  EXTRA_LDFLAGS="$EXTRA_LDFLAGS -mmacosx-version-min=13.0"
fi

ENCODERS="libopus,libmp3lame,libvorbis,aac,aac_at,flac,alac,pcm_s16le,pcm_s24le,pcm_f32le,mjpeg,png"
MUXERS="opus,ogg,mp3,ipod,mp4,mov,flac,wav,null"

cd "$SRC"
./configure \
  --prefix="$SRC/_install" \
  --disable-debug --disable-doc --disable-ffplay --disable-ffprobe \
  --disable-network --disable-avdevice --disable-indevs --disable-outdevs \
  --disable-sdl2 --disable-xlib --disable-libxcb --disable-lzma --disable-iconv \
  --disable-encoders --enable-encoder="$ENCODERS" \
  --disable-muxers --enable-muxer="$MUXERS" \
  --enable-libopus --enable-libmp3lame --enable-libvorbis \
  --extra-cflags="$EXTRA_CFLAGS" --extra-ldflags="$EXTRA_LDFLAGS"

make -j"$( (sysctl -n hw.ncpu 2>/dev/null || nproc) )"
mkdir -p "$OUT"
cp ffmpeg "$OUT/ffmpeg"
"$OUT/ffmpeg" -hide_banner -encoders | grep -E "libopus|libmp3lame|libvorbis|aac|flac|alac"
echo "Built: $OUT/ffmpeg"
