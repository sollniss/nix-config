{
  config,
  lib,
  globals,
  ...
}:
let
  network = globals.network;
  self = config.prefs.nixos.self;
  hasEntry = self != null;
in
{
  config = lib.mkIf (hasEntry && !config.networking.networkmanager.enable) (
    let
      subnet = network.subnets.${self.subnet};
    in
    {
      networking.dhcpcd.enable = false; # Enabled by default.
      networking.useNetworkd = true;
      systemd.network.networks."10-${self.subnet}" = {
        matchConfig.Name = config.prefs.nixos.interface;
        address = [
          "${self.ip}/${toString subnet.prefixLength}"
        ];
        routes = [
          { Gateway = subnet.gateway; }
        ];
        ipv6AcceptRAConfig.UseDomains = false;
        linkConfig.RequiredForOnline = "routable";
      };
    }
  );
}
