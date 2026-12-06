# After changing inputs, run `just update`; after other edits, run `just apply`.
{
  description = "Single-user NixOS development VM managed by Lima";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # Only for Mesa; see hardware.graphics.package in packages.nix.
    nixpkgs-mesa.url = "github:NixOS/nixpkgs/nixos-26.05";

    nixos-lima = {
      url = "github:nixos-lima/nixos-lima/master";
      inputs.nixpkgs.follows = "nixpkgs";
      # Only nixos-lima's dev shells use this; don't lock a second nixpkgs for it.
      inputs.nixpkgs-unstable.follows = "nixpkgs";
    };

    # Keep this release branch in step with nixpkgs.
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      nixpkgs-mesa,
      nixos-lima,
      home-manager,
      rex,
      ...
    }:
    let
      system = "aarch64-linux";
      # Lima names the guest user after the host user.
      user = "preston";
    in
    {
      nixosConfigurations.nix-dev = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs.pkgs-mesa = nixpkgs-mesa.legacyPackages.${system};
        modules = [
          nixos-lima.nixosModules.lima
          ./nixos-lima-config.nix
          ./packages.nix
        ];
      };

      # Lima creates its user at boot, outside NixOS, so Home Manager runs
      # standalone as that user instead of as a NixOS module.
      # `home-manager switch` picks this configuration by $USER.
      homeConfigurations.${user} = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.${system};
        modules = [
          rex.homeManagerModules.default
          {
            home.username = user;
            home.homeDirectory = "/home/${user}.guest";
          }
          ./home.nix
        ];
      };

      # The locked Home Manager CLI, for `nix run /etc/nixos#home-manager`
      # before the first activation puts one on PATH.
      packages.${system}.home-manager = home-manager.packages.${system}.home-manager;
    };
}
