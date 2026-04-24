{ lib
, pkgs
  # AMD's MA35D driver uses APIs (from_timer, del_timer_sync) that were removed
  # in kernel 6.16. 6.12 LTS is the most recent supported. Override when building
  # against your own kernel package set via the NixOS module.
, linuxPackages ? pkgs.linuxPackages_6_12
}:

let
  sources = pkgs.callPackage ./sources.nix { };

  # Nixpkgs' apr-1.7.6 uses `modf` but forgets to DT_NEEDED libm. Glibc 2.42's
  # IFUNC resolver then crashes the very first consumer (libvpi → liblog_ama
  # → liblog4cxx → apr). Patchelf the lib in place to add libm.
  # Upstream bug: https://github.com/NixOS/nixpkgs/issues - APR missing -lm.
  apr-fixed = pkgs.apr.overrideAttrs (old: {
    postFixup = (old.postFixup or "") + ''
      ${pkgs.patchelf}/bin/patchelf --add-needed libm.so.6 $out/lib/libapr-1.so.0
    '';
  });
  log4cxx-fixed = pkgs.log4cxx.override { apr = apr-fixed; };
in
rec {
  amd-ama-firmware = pkgs.callPackage ./firmware.nix { inherit sources; };

  amd-ama-runtime = pkgs.callPackage ./runtime.nix {
    inherit sources;
    log4cxx = log4cxx-fixed;
  };

  amd-ama-kmod = linuxPackages.callPackage ./kmod.nix { inherit sources; };

  amd-ama-ffmpeg = pkgs.callPackage ./ffmpeg.nix {
    inherit sources amd-ama-runtime;
  };
}
