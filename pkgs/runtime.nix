{ lib, stdenv, dpkg, autoPatchelfHook, log4cxx, sources }:

# AMD ships prebuilt x86_64 ELF objects (libvpi.so + closure, headers) inside
# amd-ama-core.deb. We extract only what FFmpeg's VPE plugin links against —
# libvpi, libxrm, libxrm_interface, and their transitive AMD-internal closure —
# and patchelf them to use Nix's dynamic linker + libstdc++.
#
# Other libs in the deb (libSDL2, libsndio, libzmq, libzip, libsrt, libnorm,
# libpgm, libsodium, libcrypto, libpci) are only used by AMD's helper daemons
# (xrmd, mamgmt, launcher) and are deliberately left out; nixpkgs has its own
# versions of anything an end-user would link against.
stdenv.mkDerivation {
  pname = "amd-ama-runtime";
  inherit (sources) version;

  src = sources.core-deb;

  nativeBuildInputs = [ dpkg autoPatchelfHook ];

  # AMD's bundled `liblog4cxx.so.15` was built against Ubuntu APR and has an
  # IFUNC `modf` relocation that nixpkgs APR can't satisfy — using it segfaults
  # ffmpeg at startup. Nixpkgs' log4cxx-1.6.1 exports the same SONAME
  # (liblog4cxx.so.15) built against nixpkgs APR, so we use that instead.
  buildInputs = [ stdenv.cc.cc.lib log4cxx ];

  keepLibs = [
    "libvpi.so"
    "libOpenVX.so"
    "libGAL.so"
    "libVSC.so"
    "liblog_ama.so"
    "libxrm.so.1.6.0"
    "libxrm_interface.so"
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src unpacked
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    prefix=$out/opt/amd/ama/ma35
    install -d $prefix/lib $prefix/include $out/lib $out/include

    src_lib=unpacked/opt/amd/ama/ma35/lib
    for f in $keepLibs; do
      cp "$src_lib/$f" "$prefix/lib/"
    done

    # Recreate the SONAME chain for libxrm so `-lxrm` resolves.
    ln -s libxrm.so.1.6.0 "$prefix/lib/libxrm.so.1"
    ln -s libxrm.so.1     "$prefix/lib/libxrm.so"

    # Headers for VPI and XRM / XRM-interface used by FFmpeg.
    cp -a unpacked/opt/amd/ama/ma35/include/. "$prefix/include/"

    # Conventional top-level symlinks for -L / -I.
    for f in "$prefix/lib/"*; do
      ln -s "$f" "$out/lib/$(basename "$f")"
    done
    for d in vpi xrm xrm_interface; do
      ln -s "$prefix/include/$d" "$out/include/$d"
    done

    runHook postInstall
  '';

  dontStrip = true;

  meta = {
    description = "AMD AMA userspace runtime libraries (libvpi, libxrm, …) for Alveo MA35D";
    homepage = "https://amd.github.io/ama-sdk/";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
