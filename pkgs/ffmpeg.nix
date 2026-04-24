{ lib
, stdenv
, dpkg
, pkg-config
, nasm
, yasm
, perl

  # AMA-specific
, amd-ama-runtime
, sources

  # Already enabled by AMD's configure_ma35
, srt
, freetype
, fontconfig
, zeromq
, fribidi
, harfbuzz
, zlib
, bzip2
, libuuid

  # Codecs (GPL-safe)
, x264
, libvpx
, libopus
, libvorbis
, libogg
, lame
, dav1d
, libaom
, openh264
, libtheora
, libwebp
, speex

  # Media utilities
, libass
, libbluray
, xz

  # Hardware acceleration (independent of AMA — no conflict)
, libva
, libvdpau
, libdrm

  # Audio
, alsa-lib
, libpulseaudio

  # Protocols
, openssl
, libxml2

  # Nonfree opt-in
, withNonfree ? false
, fdk_aac ? null

  # Installed binary name. Default keeps the build side-by-side with
  # `pkgs.ffmpeg`. Set to `"ffmpeg"` to make this the system ffmpeg.
, binaryName ? "ffmpeg-ama"

  # Escape hatch for further tweaks without forking the derivation.
, extraConfigureFlags ? [ ]
, extraBuildInputs ? [ ]
}:

let
  probeBinaryName = lib.replaceStrings [ "ffmpeg" ] [ "ffprobe" ] binaryName;
in

# AMD ships ffmpeg-with-MA35-patches as source (amd-ama-ffmpeg-src.deb).
  # We drive ./configure directly so stdenv's toolchain and rpath hooks behave.
  # The flag list here enables the same set of codecs/protocols as nixpkgs'
  # `ffmpeg-full`, *plus* the AMA-specific `--enable-vpe --enable-libxrm`
  # wiring — AMD's `configure_ma35` script only turned on a minimal subset.
stdenv.mkDerivation {
  pname = "amd-ama-ffmpeg";
  inherit (sources) version;

  src = sources.ffmpeg-src-deb;

  nativeBuildInputs = [ dpkg pkg-config nasm yasm perl ];

  buildInputs = [
    amd-ama-runtime
    # AMA-recommended
    srt
    freetype
    fontconfig
    zeromq
    fribidi
    harfbuzz
    zlib
    bzip2
    libuuid # xrm.h #includes <uuid/uuid.h>
    # Codecs
    x264
    libvpx
    libopus
    libvorbis
    libogg
    lame
    dav1d
    libaom
    openh264
    libtheora
    libwebp
    speex
    # Media utilities
    libass
    libbluray
    xz
    # HW accel
    libva
    libvdpau
    libdrm
    # Audio
    alsa-lib
    libpulseaudio
    # Protocols
    openssl
    libxml2
  ]
  ++ lib.optional (withNonfree && fdk_aac != null) fdk_aac
  ++ extraBuildInputs;

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src deb
    cp -a deb/opt/amd/ama/ma35/ffmpeg-src source
    chmod -R +w source
    cd source
    runHook postUnpack
  '';

  # ffmpeg's configure isn't autoconf — the stdenv hook's flags break it.
  configurePhase = ''
    runHook preConfigure

    ./configure \
      --prefix=$out \
      --enable-gpl \
      --enable-version3 \
      --enable-shared \
      --disable-stripping \
      \
      --enable-vpe \
      --enable-libxrm \
      \
      --enable-libsrt \
      --enable-libfreetype \
      --enable-libfontconfig \
      --enable-libzmq \
      --enable-libfribidi \
      --enable-libharfbuzz \
      \
      --enable-libx264 \
      --enable-libvpx \
      --enable-libopus \
      --enable-libvorbis \
      --enable-libmp3lame \
      --enable-libdav1d \
      --enable-libaom \
      --enable-libopenh264 \
      --enable-libtheora \
      --enable-libwebp \
      --enable-libspeex \
      \
      --enable-libass \
      --enable-libbluray \
      --enable-lzma \
      \
      --enable-vaapi \
      --enable-vdpau \
      --enable-libdrm \
      \
      --enable-alsa \
      --enable-libpulse \
      \
      --enable-openssl \
      --enable-libxml2 \
      \
      ${lib.optionalString withNonfree "--enable-nonfree --enable-libfdk-aac"} \
      ${lib.escapeShellArgs extraConfigureFlags} \
      \
      --extra-cflags="-I${amd-ama-runtime}/include -I${amd-ama-runtime}/include/vpi -I${amd-ama-runtime}/include/xrm -I${amd-ama-runtime}/include/xrm_interface" \
      --extra-ldflags="-L${amd-ama-runtime}/lib -Wl,-rpath=$out/lib:${amd-ama-runtime}/lib" \
      --extra-libs="-lvpi -llog_ama -lxrm -lxrm_interface -lpthread -lstdc++ -lm -ldl -lrt" \
      || { echo "=== ffbuild/config.log tail ==="; tail -80 ffbuild/config.log; exit 1; }

    runHook postConfigure
  '';

  enableParallelBuilding = true;

  postInstall = lib.optionalString (binaryName != "ffmpeg") ''
    mv $out/bin/ffmpeg  $out/bin/${binaryName}
    mv $out/bin/ffprobe $out/bin/${probeBinaryName}
    if [ -f $out/share/man/man1/ffmpeg.1 ]; then
      mv $out/share/man/man1/ffmpeg.1  $out/share/man/man1/${binaryName}.1
    fi
    if [ -f $out/share/man/man1/ffprobe.1 ]; then
      mv $out/share/man/man1/ffprobe.1 $out/share/man/man1/${probeBinaryName}.1
    fi
  '';

  passthru = { inherit binaryName probeBinaryName; };

  meta = {
    description = "FFmpeg with AMD AMA (MA35D) acceleration and a full codec set";
    homepage = "https://amd.github.io/ama-sdk/";
    license = with lib.licenses; [ gpl3Plus lgpl21Plus ];
    platforms = [ "x86_64-linux" ];
    mainProgram = binaryName;
  };
}
