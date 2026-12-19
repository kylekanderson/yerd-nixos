{
  description = "Yerd, a local PHP development environment, for NixOS";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
          system: f nixpkgs.legacyPackages.${system}
        );
    in
    {
      packages = forAllSystems (pkgs: rec {
        yerd = pkgs.callPackage ./package.nix { };
        default = yerd;
      });

      overlays.default = final: _prev: { yerd = final.callPackage ./package.nix { }; };

      nixosModules = rec {
        yerd =
          { lib, pkgs, ... }:
          {
            imports = [ ./module.nix ];
            # Build with the nixpkgs of the system. No overlay is necessary.
            programs.yerd.package = lib.mkDefault (pkgs.callPackage ./package.nix { });
          };
        default = yerd;
      };

      checks = forAllSystems (pkgs: {
        nixos = pkgs.callPackage ./test.nix { module = self.nixosModules.default; };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);
    };
}
