{
  description = "Nix packages for AMD's Advanced Media Acceleration (AMA) stack — Alveo MA35D";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    let
      supported = [ "x86_64-linux" ];
    in
    flake-utils.lib.eachSystem supported
      (system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          amaPkgs = import ./pkgs { inherit (pkgs) lib; inherit pkgs; };
        in
        {
          packages = amaPkgs // { default = amaPkgs.amd-ama-ffmpeg; };

          devShells.default = pkgs.mkShell {
            packages = [ pkgs.nix pkgs.nixpkgs-fmt ];
          };

          formatter = pkgs.nixpkgs-fmt;
        })
    // {
      overlays.default = final: _prev: (import ./pkgs { inherit (final) lib; pkgs = final; });

      nixosModules.default = import ./modules { inherit self; };
    };
}
