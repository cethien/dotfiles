{
  description = "cethien's dotfiles";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";

    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";
    nixos-hardware.url = "github:nixos/nixos-hardware";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    deploy-rs.url = "github:serokell/deploy-rs";
    deploy-rs.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    nix-gaming.url = "github:fufexan/nix-gaming";
    nix-gaming.inputs.nixpkgs.follows = "nixpkgs";

    musnix.url = "github:musnix/musnix";
    musnix.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs-unstable";

    nix-index-database.url = "github:nix-community/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs-unstable";

    stylix.url = "github:nix-community/stylix";
    stylix.inputs.nixpkgs.follows = "nixpkgs-unstable";

    zen-browser.url = "github:0xc000022070/zen-browser-flake";
    zen-browser.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # firefox-addons
    nur.url = "github:nix-community/NUR";
    nur.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Dedicated channel for Spotify Soloist's 90-day binary updates.
    # It is refreshed weekly by .github/workflows/update-flake-lock.yml.
    nixpkgs-soloist.url = "github:nixos/nixpkgs/nixos-unstable";

    spicetify-nix.url = "github:Gerg-L/spicetify-nix";
    spicetify-nix.inputs.nixpkgs.follows = "nixpkgs-unstable";

    nixcord.url = "github:FlameFlag/nixcord";
    nixcord.inputs.nixpkgs.follows = "nixpkgs-unstable";

    yazi-plugins = {
      url = "github:AminurAlam/yazi-plugins/d46e17fb73eb5bc0646d3cafb25710630a80333a";
      flake = false;
    };
  };

  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://nix-gaming.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
    ];
  };

  outputs = inputs @ {
    self,
    determinate,
    nixpkgs,
    nixpkgs-unstable,
    nixpkgs-soloist,
    spicetify-nix,
    deploy-rs,
    ...
  }: let
    stateVersion = "25.05";
    system = "x86_64-linux";

    pkgs-unstable = import nixpkgs-unstable {
      inherit system;
      config.allowUnfree = true;
      overlays = [
        # Backport hyprwm/aquamarine#477 and #478 until aquamarine > 0.16.0
        # is available. Fixes NVIDIA atomic modeset failures (aquamarine#472).
        (final: prev: {
          aquamarine = final.callPackage ./packages/aquamarine {inherit (prev) aquamarine;};
        })
      ];
    };

    firefoxAddonsPkgs = import nixpkgs-unstable {
      inherit system;
      config.allowUnfree = true;
      overlays = [inputs.nur.overlays.default];
    };

    # Keep Spotify's expiring Soloist binary on a separately refreshed channel.
    pkgs-soloist = import nixpkgs-soloist {
      inherit system;
      config.allowUnfree = true;
    };

    customAdditionsOverlay = final: prev: {
      firefox-addons = firefoxAddonsPkgs.nur.repos.rycee.firefox-addons;
      spicePkgs = inputs.spicetify-nix.legacyPackages.${system};
      geary = final.callPackage ./packages/geary {inherit (prev) geary;};
      soloist = pkgs-soloist.soloist;
      soloist-mpris = final.callPackage ./packages/soloist-mpris {};
    };

    globalNixpkgsModule = {
      nixpkgs.config.allowUnfree = true;
      nixpkgs.overlays = [
        customAdditionsOverlay
        inputs.nix-gaming.overlays.default
      ];
    };

    clientNames = ["tms-bso" "tower-of-power" "hp-430-g7"];

    hosts = import ./hosts;

    mkHost = name: host: let
      configurationModule = host.configurationModule or name;
    in
      nixpkgs.lib.nixosSystem {
        inherit system;

        specialArgs = {inherit inputs pkgs-unstable;};

        modules = [
          determinate.nixosModules.default
          globalNixpkgsModule
          inputs.disko.nixosModules.disko
          inputs.sops-nix.nixosModules.sops
          ./hosts/_common/configuration.nix
          ./hosts/${configurationModule}/configuration.nix
          {
            sops = {
              age.keyFile = "/var/lib/sops/key.txt";
              defaultSopsFile = ./secrets.enc.yml;
            };
            system = {inherit stateVersion;};
            networking.hostName = host.hostName or name;
          }
        ];
      };

    # Dedicated deploy key generated as ~/.ssh/nix-deploy.
    deployKeyPath = "~/.ssh/nix-deploy";

    mkDeployNode = name: host: {
      hostname = host.ip;
      profiles.system = {
        user = "root";
        sshUser = "nix-deploy";
        sshOpts = [
          "-i"
          deployKeyPath
          "-o"
          "ControlMaster=no"
          "-o"
          "ControlPath=none"
          "-o"
          "StrictHostKeyChecking=no"
          "-o"
          "UserKnownHostsFile=/dev/null"
        ];
        profilePath = "/nix/var/nix/profiles/system";
        path = deploy-rs.lib.${system}.activate.nixos self.nixosConfigurations.${name};
      };
    };
  in {
    nixosConfigurations =
      (builtins.listToAttrs (map (name: {
          inherit name;
          value = nixpkgs.lib.nixosSystem {
            inherit system;

            specialArgs = {inherit inputs pkgs-unstable;};

            modules = [
              determinate.nixosModules.default
              globalNixpkgsModule
              ./clients/_common/configuration.nix
              ./clients/${name}/hardware-configuration.nix
              ./clients/${name}/configuration.nix
              {
                system = {inherit stateVersion;};
                networking.hostName = name;
                _module.args = {
                  hostName = name;
                  inherit stateVersion;
                };
              }
            ];
          };
        })
        clientNames))
      // (builtins.mapAttrs mkHost hosts);

    deploy.nodes = builtins.mapAttrs mkDeployNode hosts;
    checks.${system} = deploy-rs.lib.${system}.deployChecks self.deploy;

    packages.${system} = let
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      doot = pkgs.callPackage ./packages/doot {};
      booty =
        (nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [./booty/configuration.nix];
        }).config.system.build.isoImage;
    };

    devShells.${system} = let
      pkgs = nixpkgs.legacyPackages.${system};
      doot = self.packages.${system}.doot;
    in {
      default = import ./shell.nix {inherit pkgs pkgs-unstable doot;};
    };

    templates = import ./templates;
  };
}
