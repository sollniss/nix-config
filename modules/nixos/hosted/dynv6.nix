# Publish this host's global IPv6 address on dynv6, over its HTTP update API
# (https://dynv6.com/docs/apis#update). The A record is left alone: leaving
# ipv4 unset keeps it unchanged.
#
# Runs as a dynamic user with nothing but the network: the token comes in
# through LoadCredential, so no root step has to hand it over.
{
  inputs,
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.prefs.hosted.dynv6;
  self = config.prefs.nixos.self;
  iface = config.prefs.nixos.interface;
  sandbox = inputs.self.lib.sandbox.base;
in
{
  options.prefs.hosted.dynv6.zone = lib.mkOption {
    type = lib.types.str;
    example = "example.dynv6.net";
    description = "The dynv6 zone whose AAAA record points at this host.";
  };

  config = {
    # Get exactly one global IPv6 address (EUI-64), so the one published is
    # stable. With temporary addresses around, the kernel would prefer them as
    # source (RFC 6724) and the record would follow every rotation.
    networking.tempAddresses = "disabled";
    systemd.network.networks."10-${self.subnet}" = {
      networkConfig.IPv6PrivacyExtensions = "no";
      ipv6AcceptRAConfig.DHCPv6Client = "no";
    };

    systemd.services.dynv6 = {
      description = "Publish this host's IPv6 address on dynv6";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      path = with pkgs; [
        coreutils
        curl
        findutils
        iproute2
        jq
      ];
      serviceConfig = sandbox // {
        Type = "oneshot";
        DynamicUser = true;
        StateDirectory = "dynv6";
        LoadCredential = "token:${config.prefs.secrets.dynv6Token}";
        # AF_NETLINK for the route lookup, AF_INET for the local DNS resolver.
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_NETLINK"
          "AF_UNIX"
        ];
      };
      script = ''
        set -euo pipefail
        zone=${lib.escapeShellArg cfg.zone}
        cache="$STATE_DIRECTORY/address"

        # The source address the kernel picks for the internet on the LAN
        # interface (RFC 6724): the global EUI-64 one, never the ULA. This only
        # queries the routing table, no packet is sent. Without a route (no RA
        # yet) it fails, and the next timer run tries again.
        addr="$(ip -6 -j route get 2001:4860:4860::8888 oif ${iface} | jq -er '.[0].prefsrc')"

        # Skip the API call while the address is unchanged, but resend once a
        # day in case the record was edited elsewhere.
        if [ "$(cat "$cache" 2>/dev/null)" = "$addr" ] && [ -n "$(find "$cache" -mmin -1440)" ]; then
          exit 0
        fi

        # The token goes in through curl's config on stdin, so it never shows
        # up in a command line.
        read -r token < "$CREDENTIALS_DIRECTORY/token"
        printf 'url = "https://dynv6.com/api/update?zone=%s&ipv6=%s&token=%s"\n' "$zone" "$addr" "$token" |
          curl --config - --fail-with-body --silent --show-error --max-time 30 --retry 3

        echo
        printf '%s\n' "$addr" > "$cache"
      '';
    };
    systemd.timers.dynv6 = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "1min";
        # Cheap: without an address change this is one netlink query.
        OnUnitActiveSec = "5min";
      };
    };
  };
}
