# Shared prefs: the per-host options consumed by both NixOS and home-manager.
# default.nix layers the NixOS-only nixos.* and hosted.* options on top of this;
# home-manager imports this file directly so neither exists in an HM eval.
#
# Everything declared here is copied from a NixOS host into its home-manager by
# modules/home-manager/base/prefs.nix, which lists the names: add a new one
# there too. Facts that are the same on every host are not prefs but globals
# (see /globals).
{ config, lib, ... }:
let
  inherit (lib) mkEnableOption mkOption types;
in
{
  options.prefs = {
    user.name = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Primary username, or null on hosts without an interactive user.";
    };

    user.email = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Primary email address, or null on hosts without an interactive user.";
    };

    flakePath = mkOption {
      type = types.nullOr types.str;
      default =
        if config.prefs.user.name != null then "/home/${config.prefs.user.name}/nix-config" else null;
      defaultText = lib.literalExpression ''"/home/''${config.prefs.user.name}/nix-config"'';
      description = "Local checkout of this flake, used by nh and nixd. Null without an interactive user.";
    };

    profile = {
      graphical.enable = mkEnableOption "Graphical profile capability flag.";
    };

    secrets = mkOption {
      type = types.attrsOf types.path;
      default = { };
      example = {
        wireguardPrivateKey = "/var/lib/secrets/wireguard-private-key";
      };
      description = "Named paths to out-of-band secret files on this host.";
    };
  };
}
