# Prefs: what one host chooses for itself, as opposed to the globals every
# host shares (/globals). This is the canonical entry point
# (`import ./modules/prefs`): the shared core (./common.nix) plus the
# NixOS-only options. NixOS imports this; home-manager imports ./common.nix
# and never sees the rest.
#
# What a host runs is not a pref: a hosted service is switched on by importing
# its module from modules/nixos/hosted, and that module declares its own
# settings under hosted.<service>. Only what several modules have to agree on
# is declared here: who this host is (nixos.*), and the contracts some modules
# write into and others read (nixos.addresses, hosted.subnetOnlyPorts,
# hosted.dns.cloaking). A contract nobody reads on a given host is ignored.
{
  config,
  globals,
  lib,
  ...
}:
let
  inherit (lib) mkOption types;

  hostname = config.prefs.nixos.hostname;

  address =
    description:
    mkOption {
      type = types.nullOr types.str;
      default = null;
      inherit description;
    };
in
{
  imports = [ ./common.nix ];

  options.prefs = {
    nixos = {
      hostname = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = ''
          This host's key in globals.network.hosts, where its address, keys and
          name are. A host the topology does not list uses it as its host name.
        '';
      };

      interface = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Primary network interface for this host.";
      };

      self = mkOption {
        type = types.nullOr types.raw;
        readOnly = true;
        default = if hostname != null then globals.network.hosts.${hostname} or null else null;
        defaultText = lib.literalExpression "globals.network.hosts.\${config.prefs.nixos.hostname} or null";
        description = ''
          This host's entry in the network topology (globals/network.nix),
          looked up by hostname. Null on a host the topology does not list.
        '';
      };

      # Addresses this host holds besides its primary IPv4 one (self.ip). Each
      # is set by the module that assigns it and stays null without it, so a
      # service that wants to listen there (the resolver, the NAS) binds it
      # exactly when it exists.
      addresses = {
        ula = address "Stable IPv6 ULA on the LAN. Set by hosted/slaac.nix.";
        vpn4 = address "IPv4 address inside the VPN tunnel. Set by hosted/wireguard.nix.";
        vpn6 = address "IPv6 address inside the VPN tunnel. Set by hosted/wireguard.nix.";
      };
    };

    hosted = {
      subnetOnlyPorts = {
        tcp = mkOption {
          type = types.listOf types.port;
          default = [ ];
          example = [ 22 ];
          description = ''
            TCP ports reachable only from the known subnets.
            Service modules declare their ports here instead of hand-writing
            firewall snippets; the shared renderer
            (modules/nixos/base/networking/firewall.nix) turns the merged lists into
            nftables accept-then-drop rules.
          '';
        };
        udp = mkOption {
          type = types.listOf types.port;
          default = [ ];
          example = [ 53 ];
          description = "UDP counterpart of subnetOnlyPorts.tcp.";
        };
      };

      dns.cloaking = mkOption {
        type = types.attrsOf types.str;
        default = { };
        example = {
          "calendar.pi" = "192.168.1.101";
        };
        description = ''
          Names the hosted resolver (hosted/dnscrypt.nix) answers itself,
          mapped to a fixed address. Services hosted here register their own
          name so LAN and VPN clients can reach them by name.
        '';
      };
    };
  };
}
