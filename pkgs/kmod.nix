{ lib, stdenv, dpkg, kernel, sources }:

stdenv.mkDerivation (finalAttrs: {
  pname = "amd-ama-kmod";
  version = "${sources.version}-${kernel.modDirVersion}";

  src = sources.driver-deb;

  nativeBuildInputs = [ dpkg ] ++ kernel.moduleBuildDependencies;

  # AMD's build_driver.sh pokes at environment vars and runs `make` under
  # `-o pipefail` + `tee`, which doesn't play nice with Nix's fakeroot. We
  # unpack and call the underlying make directly — same flags, no wrapper.
  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src deb
    tar -xzf deb/opt/amd/ama/ma35/module/kmod.tar.gz
    mv dkms_source_tree source
    cd source
    runHook postUnpack
  '';

  # Out-of-tree modules don't need ./configure; Kbuild reads config_evb directly.
  dontConfigure = true;

  # Hardening flags break out-of-tree kernel builds (the kernel has its own
  # hardening policy set via KBUILD_CFLAGS).
  hardeningDisable = [ "pic" "format" "fortify" "stackprotector" ];
  NIX_CFLAGS_COMPILE = "-Wno-error";

  # AQROOT is referenced from -I flags and only reaches the kernel's sub-make
  # if explicitly re-exported. `M` is always set by the kernel build to the
  # module's absolute path, so substitute it in instead.
  # Two patches:
  #  1. `$(AQROOT)` → `$(M)`. The outer Makefile sets AQROOT=`pwd` on the
  #     cmdline, but when the kernel's sub-make re-reads our Kbuild it strips
  #     that. `$(M)` is always set to the module's absolute path.
  #  2. `EXTRA_CFLAGS` → `ccflags-y`. Kernel 6.x no longer honours the legacy
  #     `EXTRA_CFLAGS` name; every define/include AMD adds gets silently
  #     dropped, surfacing as "undeclared" errors in files gated by
  #     `#if defined(USE_OSAL)`.
  postPatch = ''
    substituteInPlace Kbuild \
      --replace-fail '$(AQROOT)' '$(M)' \
      --replace-fail 'EXTRA_CFLAGS' 'ccflags-y'

    # AMD guards MODULE_IMPORT_NS(DMA_BUF) with `< 5.15`, but the DMA_BUF
    # namespace was actually introduced in 5.16. On any modern kernel the
    # import is mandatory — invert the guard.
    substituteInPlace transcoder.c \
      --replace-fail 'LINUX_VERSION_CODE < KERNEL_VERSION(5, 15, 0)' \
                     'LINUX_VERSION_CODE >= KERNEL_VERSION(5, 16, 0)'
  '';

  preBuild = ''
    export HOST=nix
  '';

  # Bypass AMD's top-level Makefile (it forces V=0 and calls make -f Kbuild
  # with its own AQROOT, making it hard to override cflags). We invoke the
  # kernel module build the standard out-of-tree way instead.
  buildPhase = ''
    runHook preBuild
    make -j$NIX_BUILD_CORES V=1 \
      -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build \
      M=$PWD \
      ARCH=${stdenv.hostPlatform.linuxArch} \
      modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm0644 ama_transcoder.ko \
      $out/lib/modules/${kernel.modDirVersion}/kernel/drivers/misc/ama_transcoder.ko
    runHook postInstall
  '';

  meta = {
    description = "AMD Alveo MA35D transcoder kernel module (ama_transcoder.ko)";
    homepage = "https://amd.github.io/ama-sdk/";
    license = lib.licenses.gpl2Plus;
    platforms = [ "x86_64-linux" ];
  };
})
