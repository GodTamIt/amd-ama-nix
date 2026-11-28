{ lib, stdenvNoCC, dpkg, sources }:

stdenvNoCC.mkDerivation {
  pname = "amd-ama-firmware";
  inherit (sources) version;

  src = sources.firmware-deb;

  nativeBuildInputs = [ dpkg ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src unpacked
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    install -d $out/lib/firmware
    install -m 0644 unpacked/lib/firmware/ama_fw_*.bin $out/lib/firmware/
    runHook postInstall
  '';

  dontFixup = true;

  meta = {
    description = "Firmware blobs for the AMD Alveo MA35D (ama_transcoder kernel module)";
    homepage = "https://amd.github.io/ama-sdk/";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
