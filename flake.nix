{
  description = "A very basic flake";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.xz";
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # catppuccin, claude-code and helix deliberately keep their own nixpkgs:
    # their packages (catppuccin.sources.cursors, claude-code, helix) are only
    # in their cachix caches as built against that nixpkgs. With a follows the
    # hashes change and all of them compile locally.
    catppuccin = {
      url = "github:catppuccin/nix";
    };
    cosmic-secret-unlock = {
      url = "github:sollniss/cosmic-secret-unlock";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    claude-code = {
      url = "github:sadjow/claude-code-nix";
    };
    helix = {
      url = "github:helix-editor/helix";
    };
    #zed-editor = {
    #  url = "github:zed-industries/zed?ref=nightly";
    #};
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      catppuccin,
      ...
    }@inputs:
    {
      formatter = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
        system:
        with nixpkgs.legacyPackages.${system};
        treefmt.withConfig {
          runtimeInputs = [
            nixfmt
          ];

          settings = {
            on-unmatched = "info";
            tree-root-file = "flake.nix";

            formatter = {
              nixfmt = {
                command = "nixfmt";
                includes = [ "*.nix" ];
              };
            };
          };
        }
      );
      # sudo nixos-rebuild switch --flake .#nixos --impure
      # sudo nixos-rebuild switch --flake github:sollniss/nix-config#nixos
      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs;
        };
        modules = [
          #./modules/prefs
          ./hosts/sollniss/desktop
          #catppuccin.nixosModules.catppuccin
        ];
      };

      nixosConfigurations.nixos-wsl = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs;
        };
        modules = [
          ./hosts/sollniss/wsl
          #catppuccin.nixosModules.catppuccin
        ];
      };

      # nixos-rebuild switch --flake .#raspberrypi --target-host root@192.168.1.101
      # nh os switch -H raspberrypi --target-host root@192.168.1.101
      nixosConfigurations.raspberrypi = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs;
        };
        modules = [
          ./hosts/raspberrypi
        ];
      };

      # The same host plus nixpkgs' SD card image builder.
      #
      # Build SD image:
      # nix build .#nixosConfigurations.raspberrypi-sd-image.config.system.build.sdImage
      # lsblk  ---------------------------------------------------------
      # sudo umount /run/media/XXXXXXX                               ↓↓↓
      # zstd -d result/sd-image/*.img.zst --stdout | sudo dd of=/dev/sda bs=4M status=progress conv=fsync
      # sudo umount /dev/sda1 /dev/sda2
      # sudo eject /dev/sda
      nixosConfigurations.raspberrypi-sd-image = nixpkgs.lib.nixosSystem {
        specialArgs = {
          inherit inputs;
        };
        modules = [
          ./hosts/raspberrypi
          ./hosts/raspberrypi/sd-image.nix
        ];
      };

      # nh home switch --impure  (once applied; programs.nh.homeFlake points here)
      # home-manager switch --flake .#terminal --impure
      # home-manager switch --flake github:sollniss/nix-config#terminal --impure
      homeConfigurations.terminal = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          system = "x86_64-linux";
          config.allowUnfree = true;
          overlays = import ./modules/overlays { inherit inputs; };
        };
        extraSpecialArgs = {
          inherit inputs;
        };
        modules = [
          ./hosts/sollniss/terminal
        ];
      };

      lib.sandbox = import ./modules/nixos/sandbox.nix;

      modules = {
        nixos = import ./modules/nixos // {
          prefs = ./modules/prefs;
        };
        homeManager = import ./modules/home-manager // {
          prefs = ./modules/prefs/common.nix;
        };
      };
    };
}
