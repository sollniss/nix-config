# Syncthing's settings for one participant, derived from the registry in
# globals (who shares which folder, globals/sync.nix) and the device
# identities in the network topology (globals/network.nix).
#
# The system-wide hub (modules/nixos/hosted/syncthing.nix) and the per-user
# peer (modules/home-manager/services/syncthing.nix) both call this: the NixOS
# and the home-manager services.syncthing.settings take the same shape, and
# every participant has to derive the same picture from the same registry.
{
  settings =
    {
      globals,
      # This participant's name (the name of its globals.network.hosts entry).
      self,
      # The folders it takes part in: registry name -> local path.
      folders,
      # Registry name -> file holding the folder's encryption password. Needed
      # for a folder shared with an untrusted host, by everyone but that host.
      encryptionKeys ? { },
      # Whether to dial peers on the VPN at their tunnel address as well.
      # Only a host that can route into the tunnel (the VPN server) reaches it.
      dialVpnPeers ? false,
    }:
    let
      inherit (globals) network sync;
      port = toString sync.port;
      discoveryPort = toString sync.discoveryPort;

      # The registry names its members by host name, so look hosts up by that.
      hosts = builtins.listToAttrs (
        map (host: {
          inherit (host) name;
          value = host;
        }) (builtins.attrValues network.hosts)
      );

      isPeer = name: name != self && hosts.${name}.syncthingId != null;

      # Global discovery and relays are off, so a peer with a fixed address is
      # dialed statically. A LAN peer always answers at its address. A VPN
      # peer only answers at its tunnel address while its tunnel is up, and is
      # on the LAN under a DHCP address the rest of the time: "dynamic" finds
      # it there through local announcements.
      addressesFor =
        host:
        let
          static = "tcp://${host.ip}:${port}";
        in
        if host.subnet == "lan" then
          [ static ]
        else if dialVpnPeers then
          [
            static
            "dynamic"
          ]
        else
          [ "dynamic" ];
    in
    {
      options = {
        # LAN and VPN only.
        globalAnnounceEnabled = false;
        localAnnounceEnabled = true;
        relaysEnabled = false;
        # No UPnP/NAT-PMP mapping.
        natEnabled = false;
        # Usage reporting: 0 means undecided (Syncthing asks at some point),
        # -1 means no.
        urAccepted = -1;

        listenAddresses = [
          "tcp://:${port}"
          "quic://:${port}"
        ];
        localAnnouncePort = sync.discoveryPort;
        localAnnounceMCAddr = "[ff12::8384]:${discoveryPort}";
      };

      devices = builtins.listToAttrs (
        map (name: {
          inherit name;
          value = {
            id = hosts.${name}.syncthingId;
            addresses = addressesFor hosts.${name};
          };
        }) (builtins.filter isPeer (builtins.attrNames hosts))
      );

      folders = builtins.mapAttrs (
        name: path:
        let
          folder = sync.folders.${name};
          untrusted = builtins.elem self folder.untrusted;
        in
        {
          inherit path;
          inherit (folder) id;
          type =
            if untrusted then
              "receiveencrypted"
            else if builtins.elem self folder.receiveOnly then
              "receiveonly"
            else
              "sendreceive";
          # An untrusted peer only ever gets ciphertext, encrypted with the
          # folder's password by every host that can read the folder.
          devices = map (
            peer:
            if builtins.elem peer folder.untrusted && !untrusted then
              {
                name = peer;
                encryptionPasswordFile = encryptionKeys.${name};
              }
            else
              peer
          ) (builtins.filter isPeer folder.hosts);
        }
      ) folders;
    };
}
