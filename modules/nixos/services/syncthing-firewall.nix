# Syncthing's ports, open to the known subnets only: the sync protocol (TCP)
# and QUIC (UDP) on one port, local discovery on the other.
#
# Imported by the hub (../hosted/syncthing.nix), and by a host whose user runs
# a Syncthing peer under home-manager, which cannot open ports itself.
{ globals, ... }:
{
  prefs.hosted.subnetOnlyPorts = {
    tcp = [ globals.sync.port ];
    udp = [
      globals.sync.port
      globals.sync.discoveryPort
    ];
  };
}
