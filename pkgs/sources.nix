{ fetchurl, runCommand, unzrip }:
let
  # AMD AMA Video SDK pinned to v1.5.0 (20260424092403).
  # AMD now distributes the SDK as a single zip of .deb/.rpm files; the old
  # packages.xilinx.com apt feed returns 401.
  # Docs: https://amd.github.io/ama-sdk/latest/
  sdkVersion = "1.5.0";
  version = "${sdkVersion}-20260424092403";

  zip = fetchurl {
    name = "ma35d_ama_sdk_${sdkVersion}.zip";
    url = "https://www.amd.com/content/dam/amd/en/documents/products/adaptive-socs-and-fpgas/guest-resources/2026/sdk/ma35d_ama_sdk_${sdkVersion}.zip";
    # AMD's CDN resets the connection for curl's default user agent
    # (`curl/x.y Nixpkgs/z`), so present a browser-like one instead.
    curlOptsList = [ "--user-agent" "Mozilla/5.0" ];
    hash = "sha256-qxuWz0FDZOcKi1bJqCEnk44YCGZOVwsYQ3tjMRhTkmo=";
  };

  # Unpack once and keep only the .debs (plus license texts); the .rpm
  # duplicates are dropped.
  sdk = runCommand "ma35d-ama-sdk-${version}" { nativeBuildInputs = [ unzrip ]; } ''
    unzrip ${zip} -d unpacked
    install -d $out
    cp unpacked/${sdkVersion}/*.deb unpacked/${sdkVersion}/*.pdf unpacked/${sdkVersion}/*.txt $out/
  '';

  deb = name: "${sdk}/amd-ama-${name}_${version}.x86_64.deb";
in
{
  inherit version sdk;

  core-deb = deb "core";
  driver-deb = deb "driver";
  firmware-deb = deb "firmware";
  ffmpeg-src-deb = "${sdk}/amd-ama-ffmpeg-src_${version}.noarch.deb";
}
