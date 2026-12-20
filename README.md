# tools-or

This repository builds the optional **OnAir SDR** codec libraries and voice
codec plug-ins for **Android arm64-v8a** (bionic) with GitHub Actions.

Every push to `main` (or a manual **Actions → Build Android arm64 codecs → Run
workflow**) builds all libraries with the Android NDK r27c (API 28, 16 KB page
alignment) and publishes:

- the Actions artifact **`tools-or-android-arm64`**
- a GitHub **Release** named `android-arm64-<run number>` with
  **`tools-or-android-arm64.zip`**

Download the zip from **Releases** and import it in OnAir SDR:
**Settings → Codecs → Import .so or .zip**.

## What is in the zip

| File | Source / purpose |
| --- | --- |
| `libmbe.so` | [mbelib](https://github.com/lwvmobile/mbelib) — DMR, P25, NXDN, dPMR, D-STAR voice |
| `libmbe-neo.so` | [mbelib-neo](https://github.com/arancormonk/mbelib-neo) — same modes, newer fork |
| `libfaad.so` | [FAAD2 2.11.2](https://github.com/knik0/faad2) — DAB+ HE-AAC |
| `libfaad_hdc.so` | FAAD2 2.11.2 + [nrsc5 HDC patch](https://github.com/theori-io/nrsc5) — HD Radio sound |
| `libmp3lame.so` | [LAME 3.100](https://lame.sourceforge.io) — MP3 recording |
| `libfdk-aac.so` | [fdk-aac](https://github.com/mstorsjo/fdk-aac) — xHE-AAC for DRM |
| `libcodec2.so` | [codec2 1.2.0](https://github.com/drowe67/codec2) — FreeDV and M17 speech |
| `libonair_dra.so` | DRA+ add-on (decoder from [maliwen2015/ffmpeg_cavs_dra](https://github.com/maliwen2015/ffmpeg_cavs_dra)) — CDR sound |
| `libac4dec.so` | [libac4dec](https://github.com/Felbs/ac4-decoder) — ATSC 3.0 AC-4 sound |
| `libavcodec.so`, `libavutil.so`, `libswresample.so` | [FFmpeg 7.1.2](https://ffmpeg.org) + CAVS/AVS+ patch |
| `onair-codec-ambe.so` | D-STAR AMBE plug-in |
| `onair-codec-ambe2.so` | DMR/NXDN/dPMR AMBE+2 plug-in |
| `onair-codec-imbe.so` | P25 phase 1 IMBE plug-in |
| `onair-codec-tetra.so` | TETRA voice plug-in |
| `onair-codec-ysf.so` | Yaesu System Fusion plug-in |

The plug-ins are made from OnAir SDR's
[`onair_codec_wrapper.c`](https://github.com/adswill/OnAir-SDR/blob/main/tools/codec-builder/onair_codec_wrapper.c)
against a static mbelib-neo, exactly like the upstream `build-codecs.sh` helper.

> **AC-4 / DRA / AVS+:** AC-4 is handled by `libac4dec` (which OnAir prefers).
> DRA/CDR sound is handled by `libonair_dra`. The FFmpeg libraries here are the
> AVS+ (CAVS) build; they do not contain an AC-4 decoder or an FFmpeg DRA
> decoder. OnAir's own bundled FFmpeg handles the other codecs.

## Repository layout

```
.github/workflows/build-android.yml   CI: build + zip + Release
scripts/build-android.sh              single build script used by CI
patches/faad2-hdc-support.patch       nrsc5 HDC patch for FAAD2 2.11.2
patches/ffmpeg-cavs-dra.patch         AVS+ / DRA decoder patch for FFmpeg 7.1.2
third_party/onair/                    OnAir codec wrapper + DRA add-on build files
```

Upstream versions are pinned in `scripts/build-android.sh`. The licence texts
of the built libraries are collected in the zip's `licenses/` folder.

## Local build

```bash
export ANDROID_NDK_HOME=/path/to/android-ndk-r27c
bash scripts/build-android.sh
```

Requires bash, curl, git-free source downloads, CMake, Ninja, make, Python 3,
`patch`, `zip`, `xz`, and the NDK's LLVM toolchain. The output zip is written
to `out/tools-or-android-arm64.zip`.

## Legal note

Some of these codecs (AMBE/IMBE/AMBE+2, TETRA, HDC, DRA+, AC-4, xHE-AAC, …)
may be covered by patents in your country. Building and using them is your own
responsibility; check the laws where you live. OnAir never decrypts encrypted
radio traffic and this repository does not provide any key material.
