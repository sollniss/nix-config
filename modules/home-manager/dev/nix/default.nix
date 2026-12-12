{
  config,
  globals,
  osConfig ? null,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dev.nix;
  flakePath = config.prefs.flakePath;
  flake = ''(builtins.getFlake "${flakePath}")'';
  # The nixosConfigurations attribute to complete against: this host's, which
  # is named after its hostname in flake.nix. Standalone HM has no osConfig
  # and falls back to the desktop.
  host = if osConfig != null then osConfig.networking.hostName else globals.network.hosts.nixos.name;
  # The user's evaluated options, so modules imported per user (prefs, dev,
  # theme) complete too, not just upstream home-manager. Under NixOS they live
  # in the host's home-manager.users; standalone HM has its own configuration.
  homeManagerOptions =
    if osConfig != null then
      "${flake}.nixosConfigurations.${host}.options.home-manager.users.valueMeta.attrs.${config.home.username}.configuration.options"
    else if cfg.homeConfiguration != null then
      "${flake}.homeConfigurations.${cfg.homeConfiguration}.options"
    else
      null;
in
{
  imports = [
    ./ai.nix
    ./helix.nix
    ./zed.nix
  ];

  options.dev.nix.neededPackages = lib.mkOption {
    type = lib.types.listOf lib.types.package;
    readOnly = true;
    default = with pkgs; [
      nixd
      #alejandra
      nixfmt
    ];
  };

  options.dev.nix.homeConfiguration = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "terminal";
    description = ''
      Name of this configuration under the flake's homeConfigurations, for
      standalone home-manager. nixd completes home-manager options against it.
    '';
  };

  # Option sets nixd completes against. nixd offers both sets everywhere, it
  # can't tell a NixOS module from a home-manager one.
  options.dev.nix.nixdSettings = lib.mkOption {
    type = lib.types.attrs;
    readOnly = true;
    internal = true;
    default = lib.optionalAttrs (flakePath != null) {
      nixpkgs.expr = "import ${flake}.inputs.nixpkgs { }";
      options = {
        nixos.expr = "${flake}.nixosConfigurations.${host}.options";
      }
      // lib.optionalAttrs (homeManagerOptions != null) {
        home-manager.expr = homeManagerOptions;
      };
    };
  };
}
