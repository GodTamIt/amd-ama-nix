{ self }:
{ config, lib, pkgs, ... }:

let
  cfg = config.hardware.amd-ama;
  amaPkgs = self.packages.${pkgs.stdenv.hostPlatform.system};
  kmodFor = kernelPackages:
    (import ../pkgs { inherit lib pkgs; linuxPackages = kernelPackages; }).amd-ama-kmod;
  ffmpegPkg = amaPkgs.amd-ama-ffmpeg.override { binaryName = cfg.ffmpegBinaryName; };
in
{
  options.hardware.amd-ama = {
    enable = lib.mkEnableOption "AMD Advanced Media Acceleration (Alveo MA35D)";

    installFfmpeg = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to install the AMA-enabled FFmpeg into systemPackages.
      '';
    };

    ffmpegBinaryName = lib.mkOption {
      type = lib.types.str;
      default = "ffmpeg-ama";
      example = "ffmpeg";
      description = ''
        Installed name of the AMA FFmpeg binary. The default
        (`ffmpeg-ama`) keeps this package side-by-side with
        `pkgs.ffmpeg`. Set to `"ffmpeg"` to make this *the* ffmpeg on
        the system — but then don't also put `pkgs.ffmpeg` in
        `environment.systemPackages`, or the activation will fail with
        a `bin/ffmpeg` collision.

        The ffprobe binary is renamed in lockstep: `ffmpeg-ama` →
        `ffprobe-ama`, `ffmpeg` → `ffprobe`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    boot.extraModulePackages = [ (kmodFor config.boot.kernelPackages) ];
    boot.kernelModules = [ "ama_transcoder" ];

    hardware.firmware = [ amaPkgs.amd-ama-firmware ];

    # AMD's driver expects FLR disabled and VF auto-probe off before the module
    # binds. Mirror the behavior of the upstream udev trigger without invoking
    # an imperative shell script from /opt.
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x10ee", ATTR{device}=="0x5070", ATTR{reset_method}!="", RUN+="${pkgs.bash}/bin/sh -c 'echo > /sys%p/reset_method'"
      ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x10ee", ATTR{device}=="0x5070", ATTR{sriov_drivers_autoprobe}!="0", RUN+="${pkgs.bash}/bin/sh -c 'echo 0 > /sys%p/sriov_drivers_autoprobe'"
    '';

    environment.systemPackages = lib.mkIf cfg.installFfmpeg [ ffmpegPkg ];
  };
}
