# Centralized Syncthing folder registry
#
# A Syncthing folder is shared state: every participating device must agree on
# the folder ID, or they sync nothing. This file is the one place those IDs
# live, next to which hosts share each folder. The hosts are taken from the
# network topology (./network.nix), so their names are written down there only.
# Only the ID and the membership are global; every host picks its own local
# path for a folder in its own configuration.
#
# Device identities are per-host, so they live in network.nix (syncthingId),
# like wgPubKey and hostPubKey.
# Called with the name of every host in the topology, by its key there.
names:
let
  inherit (names) nixos raspberrypi phone-d;
in
{
  folders = {
    keepass = {
      id = "crijs-3d7pa";
      hosts = [
        nixos
        raspberrypi
        phone-d
      ];
      untrusted = [ raspberrypi ];
    };
    photos = {
      id = "0zloo-2xerr";
      hosts = [
        nixos
        raspberrypi
        phone-d
      ];
    };
    memos = {
      id = "p7pmi-8794o";
      hosts = [
        nixos
        raspberrypi
        phone-d
      ];
      untrusted = [ raspberrypi ];
    };
    nas-photos = {
      id = "nas-photos";
      hosts = [
        nixos
        raspberrypi
      ];
      receiveOnly = [ nixos ];
    };
    nas-music = {
      id = "nas-music";
      hosts = [
        nixos
        raspberrypi
      ];
      receiveOnly = [ nixos ];
    };
    nas-books = {
      id = "nas-books";
      hosts = [
        nixos
        raspberrypi
      ];
      receiveOnly = [ nixos ];
    };
    postgres-dumps = {
      id = "postgres-dumps";
      hosts = [
        nixos
        raspberrypi
      ];
      receiveOnly = [ nixos ];
    };
  };
}
