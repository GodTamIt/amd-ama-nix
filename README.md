# amd-ama-nix

Nix flake that packages AMD's [Advanced Media Acceleration (AMA) SDK](https://amd.github.io/ama-sdk/)
for NixOS — primarily for the [Alveo MA35D](https://www.amd.com/en/products/accelerators/alveo/ma35d.html)
card.

Tracks SDK release **v1.5.0** (2026-04-24). The SDK zip is fetched from AMD's
website ([`ma35d_ama_sdk_1.5.0.zip`](https://www.amd.com/content/dam/amd/en/documents/products/adaptive-socs-and-fpgas/guest-resources/2026/sdk/ma35d_ama_sdk_1.5.0.zip))
and its `.deb`s are unpacked at build time; nothing is vendored in this repo.
(The old `packages.xilinx.com` apt feed that earlier versions of this flake
used now returns HTTP 401.)

## What you get

| Package            | Source                             | Description                                                 |
| ------------------ | ---------------------------------- | ----------------------------------------------------------- |
| `amd-ama-firmware` | `amd-ama-firmware.deb`             | The 8 `ama_fw_*.bin` blobs that the kernel module loads.    |
| `amd-ama-runtime`  | `amd-ama-core.deb`                 | Prebuilt `libvpi`, `libxrm`, headers. Patchelf'd for NixOS. |
| `amd-ama-kmod`     | `amd-ama-driver.deb` (kmod.tar.gz) | Out-of-tree `ama_transcoder.ko`, built against your kernel. |
| `amd-ama-ffmpeg`   | `amd-ama-ffmpeg-src.deb`           | FFmpeg 8.0 with AMD's VPE/AMA patches + a full codec set.   |

## Quick start

Add the flake to another flake's inputs and import the NixOS module:

```nix
{
  inputs.amd-ama.url = "github:GodTamIt/amd-ama-nix";

  outputs = { self, nixpkgs, amd-ama, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        amd-ama.nixosModules.default
        ({ ... }: {
          nixpkgs.config.allowUnfree = true; # runtime libs are redistributable-unfree
          hardware.amd-ama.enable = true;
        })
        ./configuration.nix
      ];
    };
  };
}
```

That gives you:

- `ama_transcoder.ko` auto-loaded at boot, firmware staged in `/lib/firmware/`
- PCI reset-method / SR-IOV autoprobe tweaks applied via udev
- `ffmpeg-ama` (the AMA-patched build) on the system `PATH`, installed
  side-by-side with whatever `pkgs.ffmpeg` you already have

To install one-off via `nix run`:

```console
$ nix run github:GodTamIt/amd-ama-nix -- -hide_banner -codecs | grep _ama
```

## FFmpeg build — what's enabled

The FFmpeg derivation enables the same external codecs as `pkgs.ffmpeg-full`,
on top of AMD's AMA plugins:

- **AMA (via `libvpi` + `libxrm`)** — `h264_ama`, `hevc_ama`, `av1_ama`,
  `vp9_ama`, `jpeg_ama`, `ljpeg_ama` and the matching filters.
- **Video codecs** — libx264, libvpx (VP8/VP9), libaom (AV1 enc),
  libdav1d (AV1 dec), libopenh264, libtheora, libwebp.
- **Audio codecs** — libopus, libvorbis, libmp3lame, libspeex.
- **HW accel (independent of AMA)** — VAAPI, VDPAU, libdrm. Useful on
  mixed systems (e.g. AMD APU + MA35D card).
- **Audio I/O** — ALSA, PulseAudio.
- **Containers / misc** — libass, libbluray, lzma, libxml2 (DASH),
  OpenSSL, libsrt, libzmq, libfreetype / libfontconfig / libfribidi /
  libharfbuzz.

**Not enabled**:

- `libx265` — was incompatible with nixpkgs' x265 4.x under AMD's FFmpeg 7.1
  (SDK 1.4.0); not yet re-tested on FFmpeg 8.0. Use `hevc_ama`, or try
  enabling it via `extraConfigureFlags` + `extraBuildInputs`.
- `libsvt-av1` — same story (nixpkgs has SVT-AV1 3.x). Use `av1_ama` or
  `libaom`.
- `libfdk-aac` — nonfree, opt-in:

  ```nix
  (amd-ama.packages.x86_64-linux.amd-ama-ffmpeg.override {
    withNonfree = true;
    fdk_aac = pkgs.fdk_aac;
  })
  ```

**Want more?** `extraConfigureFlags` and `extraBuildInputs` are plumbed through:

```nix
amd-ama.packages.x86_64-linux.amd-ama-ffmpeg.override {
  extraBuildInputs = [ pkgs.libjxl ];
  extraConfigureFlags = [ "--enable-libjxl" ];
}
```

## Binary name

By default the package installs `bin/ffmpeg-ama` and `bin/ffprobe-ama` so it
cannot collide with `pkgs.ffmpeg`. Three ways to change that:

**As a module option** (most users):

```nix
hardware.amd-ama = {
  enable = true;
  ffmpegBinaryName = "ffmpeg";   # → bin/ffmpeg + bin/ffprobe
};
```

If you do this, don't also have `pkgs.ffmpeg` in your `environment.systemPackages`
— NixOS will refuse the activation with a `bin/ffmpeg` collision.

**As a package override** (if you're pulling the package in yourself rather
than using the module):

```nix
environment.systemPackages = [
  (amd-ama.packages.x86_64-linux.amd-ama-ffmpeg.override {
    binaryName = "ffmpeg";
  })
];
```

**Opt out of installing ffmpeg entirely** — the kernel module and firmware are
still wired up, but the binary isn't placed on `PATH`:

```nix
hardware.amd-ama = {
  enable = true;
  installFfmpeg = false;
};
```

The ffprobe binary is always renamed in lockstep: `ffmpeg-ama` → `ffprobe-ama`,
`ffmpeg` → `ffprobe`, `foo` → `fooprobe` (via a simple `s/ffmpeg/ffprobe/`
substitution).

## Kernel support

As of SDK 1.5.0, AMD's driver handles the `from_timer` / `del_timer_sync`
renames from Linux 6.15/6.16. The module builds against whatever
`boot.kernelPackages` your system uses; it has been compile-tested against
6.12 LTS, 6.18 (nixpkgs default) and 7.0 (`linuxPackages_latest`).

## Status

- ✅ Builds on `x86_64-linux`, `nix flake check` passes.
- ✅ `ffmpeg -codecs` lists `h264_ama`, `hevc_ama`, `av1_ama`, `vp9_ama`, `jpeg_ama`
  alongside libx264, libaom, libdav1d, libvpx, libopus, VAAPI, etc.
- ⏳ No hardware-in-loop test yet. Runtime correctness on an actual MA35D has
  not been verified.
- ⏳ XMA / XRM daemons (`xrmd`, `mamgmt`, `mautil`) are not packaged yet. AMD
  ships them as prebuilt ELFs with non-contiguous PT_NOTE segments that
  `patchelf` can't rewrite. Only `libvpi` and headers are installed today.

## Known quirks the flake handles

- **AMD's CDN rejects curl's user agent** — `amd.com` resets the connection
  for `curl/…` user agents, so the zip is fetched with a browser-like one.
  (This is also why it can't be a plain flake input.)
- **`$(AQROOT)` path capture** — AMD's Kbuild uses `AQROOT` which the kernel's
  inner make doesn't re-export. We swap it for `$(M)`.
- **nixpkgs `apr-1.7.6` missing `-lm`** — `modf` IFUNC fails to resolve at
  `dlopen`, segfaulting `ffmpeg` startup. We override APR with
  `--add-needed libm.so.6`.

## Layout

```
pkgs/
  sources.nix   # pinned SDK zip URL + hash, unpacked to the .debs
  firmware.nix  # extracts /lib/firmware/ama_fw_*.bin from the firmware deb
  runtime.nix   # libvpi + closure, patchelf'd
  kmod.nix      # out-of-tree kernel module
  ffmpeg.nix    # FFmpeg build
  default.nix   # wires them together (and applies APR fixup)
modules/
  default.nix   # NixOS module (hardware.amd-ama.enable)
flake.nix       # inputs + outputs
```
