{ config, lib, ... }:
let
  self = config.prefs.nixos.self;
  hasEntry = self != null && self.dns != [ ];

  fallbackDns = [
    # Quad9
    "2620:fe::fe"
    "2620:fe::9"
    "9.9.9.9"
    "149.112.112.112"
  ];

  dnsServers = if hasEntry then self.dns else fallbackDns;
in
{
  networking = {
    nameservers = dnsServers;
    # Prevent other network managers from overriding the dns settings.
    dhcpcd.extraConfig = "nohook resolv.conf";
    networkmanager.dns = lib.mkIf config.networking.networkmanager.enable "none";

    # We write our own resolv.conf.
    resolvconf.enable = lib.mkIf hasEntry (lib.mkForce false);
  };

  environment.etc."resolv.conf" = lib.mkIf hasEntry {
    text = lib.concatMapStrings (ns: "nameserver ${ns}\n") dnsServers;
  };

  services.resolved.enable = false;
}
