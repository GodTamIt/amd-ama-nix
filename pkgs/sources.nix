{ fetchurl }:
let
  # AMD AMA Video SDK pinned to v1.4.0 (20251217195941).
  # Feed: https://packages.xilinx.com/artifactory/debian-packages
  # Docs: https://amd.github.io/ama-sdk/latest/package_feed.html
  version = "1.4.0-20251217195941";
  base = "https://packages.xilinx.com/artifactory/debian-packages/pool";
in
{
  inherit version;

  core-deb = fetchurl {
    url = "${base}/amd-ama-core_${version}-amd64.deb";
    sha256 = "4ee3cb0377d41d3274a383aef63cf1be89a6a09b62ac3a816f342e573b6567b1";
  };

  driver-deb = fetchurl {
    url = "${base}/amd-ama-driver_${version}-amd64.deb";
    sha256 = "15caf03cb086471dab56fd7d271534d06738457b7760b5058a8eea997aaaa6ce";
  };

  ffmpeg-src-deb = fetchurl {
    url = "${base}/amd-ama-ffmpeg-src_${version}-amd64.deb";
    sha256 = "b33cce25f1773ccf4e392daa718d2ac29d220ff67e12415222d305068caf8fac";
  };
}
