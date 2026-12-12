# A stable LAN ULA for this host, and optionally Router Advertisements for it.
{
  config,
  globals,
  lib,
  ...
}:
let
  cfg = config.prefs.hosted.slaac;
  network = globals.network;
  hostname = config.prefs.nixos.hostname;
  self = config.prefs.nixos.self;
  lan = network.subnets.${self.subnet};
in
{
  options.prefs.hosted.slaac.sendRA = lib.mkOption {
    type = lib.types.bool;
    default = true;
    example = false;
    description = ''
      Also emit Router Advertisements from this host, announcing the ULA
      prefix on-link and this host as the IPv6 resolver (RA RDNSS,
      RFC 8106), with RouterLifetime 0 so it is never treated as a
      default router.

      Only needed when the LAN's real router cannot advertise a resolver
      itself. That was true of the TP-Link Archer AX10, whose DHCPv6 DNS
      field rejects ULAs (it is a WAN field), leaving RA RDNSS from here
      as the only way to point clients at this host - and it only ever
      reached clients that honour RDNSS, so DHCPv6-only clients still
      leaked to whatever public resolver the router handed out.

      Set false when the router runs OpenWrt: odhcpd advertises the
      resolver over RA RDNSS *and* DHCPv6, which covers both kinds of
      client consistently, and one RA sender per link is easier to
      reason about than two.
    '';
  };

  config = {
    assertions = [
      {
        assertion = self.ip6 != null && lan.cidr6 != null && lan.prefixLength6 != null;
        message = "hosted/slaac.nix: host ${hostname} needs an ip6 and its subnet a cidr6/prefixLength6 (globals/network.nix).";
      }
    ];

    # Let the services on this host know they can bind the address.
    prefs.nixos.addresses.ula = self.ip6;

    systemd.network.networks."10-${self.subnet}" = {
      # Static ULA this host answers DNS on. Merges with the IPv4 address list
      # set in base/networking/static.nix.
      address = [ "${self.ip6}/${toString lan.prefixLength6}" ];

      # Advertise the ULA prefix and this host as an IPv6 resolver.
      networkConfig.IPv6SendRA = lib.mkIf cfg.sendRA true;
      ipv6SendRAConfig = lib.mkIf cfg.sendRA {
        # Not a default router.
        RouterLifetimeSec = 0;
        EmitDNS = true;
        DNS = [ self.ip6 ];
      };
      ipv6Prefixes = lib.mkIf cfg.sendRA [
        {
          Prefix = lan.cidr6;
          OnLink = true;
          AddressAutoconfiguration = true;
        }
      ];
    };
  };
}
