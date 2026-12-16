{ inputs, ... }:
{
  imports = [
    inputs.self.modules.nixos.prefs
    ./hardware-configuration.nix
    ./configuration.nix
  ];

  prefs = {
    nixos.hostname = "raspberrypi";

    # Settings of the hosted services. Which ones run is decided by the
    # imports in ./configuration.nix.
    hosted = {
      slaac.sendRA = false;
      # Read-only index over a folder on the NAS share: drop photos in over
      # SMB/NFS and they appear in Immich, no upload needed.
      photos.externalLibrary = "/srv/nas/photos";
      # Navidrome reads its library straight from a folder on the NAS share.
      music.musicFolder = "/srv/nas/music";
      # Stump reads its library straight from a folder on the NAS share.
      books.library = "/srv/nas/books";
      nas.path = "/srv/nas";
      sync = {
        folders = {
          # Sync the phone's camera inbox directly onto the NAS and into immich.
          # Deletes propagate up.
          photos = "/srv/nas/photos/phone";
          # Ciphertext-only replicas
          keepass = "/mnt/pool/sync/keepass";
          memos = "/mnt/pool/sync/memos";
          # NAS media trees, backed up onto the desktop. The photos folder
          # above is nested in nas-photos and automatically excluded from it.
          nas-photos = "/srv/nas/photos";
          nas-music = "/srv/nas/music";
          nas-books = "/srv/nas/books";
          # Nightly database dumps (postgres-dump in ./configuration.nix),
          # backed up onto the desktop.
          postgres-dumps = "/mnt/pool/sync/postgres";
        };
      };
    };

    secrets = {
      # The zone name and its HTTP token, from https://dynv6.com/keys#token.
      # install -Dm0400 -o root -g root /dev/stdin /var/lib/secrets/dynv6-zone
      dynv6Zone = "/var/lib/secrets/dynv6-zone";
      dynv6Token = "/var/lib/secrets/dynv6-token";
      # install -Dm0400 -o root -g root /dev/stdin /var/lib/secrets/samba-password
      sambaPassword = "/var/lib/secrets/samba-password";

      # Generated automatically.
      immichApiKey = "/var/lib/secrets/immich-api-key";
      wireguardPrivateKey = "/var/lib/secrets/wireguard-private-key";
    };
  };
}
