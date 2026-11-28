{ lib, stdenv, dpkg, kernel, kernelModuleMakeFlags, sources }:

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

  # `$(AQROOT)` → `$(M)`. The outer Makefile sets AQROOT=`pwd` on the
  # cmdline, but when the kernel's sub-make re-reads our Kbuild it strips
  # that. `$(M)` is always set by the kernel build to the module's absolute
  # path, so substitute it in instead.
  #
  # (As of SDK 1.5.0, AMD's Kbuild uses `ccflags-y` instead of the legacy
  # `EXTRA_CFLAGS`, guards `MODULE_IMPORT_NS(DMA_BUF)` correctly, and shims
  # the 6.15/6.16 timer API renames — those patches are no longer needed.)
  postPatch = ''
    substituteInPlace Kbuild \
      --replace-fail '$(AQROOT)' '$(M)'
  '';

  preBuild = ''
    export HOST=nix
  '';

  # Bypass AMD's top-level Makefile (it forces V=0 and calls make -f Kbuild
  # with its own AQROOT, making it hard to override cflags). We invoke the
  # kernel module build the standard out-of-tree way instead.
  # Go through kbuild for both build and install. `kernelModuleMakeFlags`
  # carries nixpkgs' `cmd_sign` override (kmodigest), so `modules_install`
  # emits the per-module `ama_transcoder.ko.cer` that `aggregateModules`
  # requires — a hand-rolled `install` of the .ko fails the system build.
  makeFlags = kernelModuleMakeFlags ++ [
    "-C"
    "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    "M=$(PWD)"
    "V=1"
    "INSTALL_MOD_PATH=${placeholder "out"}"
    "INSTALL_MOD_DIR=kernel/drivers/misc"
    "DEPMOD=true"
  ];

  buildFlags = [ "modules" ];
  installTargets = [ "modules_install" ];

  meta = {
    description = "AMD Alveo MA35D transcoder kernel module (ama_transcoder.ko)";
    homepage = "https://amd.github.io/ama-sdk/";
    license = lib.licenses.gpl2Plus;
    platforms = [ "x86_64-linux" ];
  };
})
