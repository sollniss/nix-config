# Encrypted data volumes
{
  config,
  pkgs,
  ...
}:
let
  # blkid -s UUID -o value /dev/nvme0n1p2
  backupUuid = "7394c1e5-feea-4651-a40f-925e4d62b67d";
  # blkid -s UUID -o value /dev/nvme0n1p5
  vaultUuid = "27d3a3f7-df87-4c2a-9ba4-fdbc5a8a7533";
  # The btrfs inside it, while open: blkid -s UUID -o value /dev/mapper/vault
  vaultFsUuid = "871755ed-a71c-47ba-8d97-2216a123604e";

  backupKeyFile = "/var/lib/secrets/luks-backup.key";

  vaultMount = "/vault";
  btrfsOpts = [
    "compress=zstd"
    "noatime"
    "nosuid"
    "nodev"
  ];

  vault = pkgs.writeShellApplication {
    name = "vault";
    runtimeInputs = with pkgs; [
      coreutils
      udisks
      util-linux
    ];
    text = ''
      dev=/dev/disk/by-uuid/${vaultUuid}
      mapper=/dev/mapper/vault
      mount=${vaultMount}

      cmd="''${1-status}"

      # Runs as the user. udisksd does the unlocking and mounting, behind the
      # polkit rule below, so this goes the same way as the file manager: same
      # mapper name (from crypttab), same mount point and options (from fstab),
      # and udisks knows who opened it. status is two stat calls against a
      # 0555 mountpoint and world-readable /dev/mapper, so it needs nothing.
      case "$cmd" in
        open)
          [ -e "$mapper" ] || udisksctl unlock -b "$dev" >/dev/null
          mountpoint -q "$mount" || udisksctl mount -b "$mapper" >/dev/null
          echo "vault: open at $mount"
          ;;
        close)
          ! mountpoint -q "$mount" || udisksctl unmount -b "$mapper" >/dev/null
          [ ! -e "$mapper" ] || udisksctl lock -b "$dev" >/dev/null
          echo "vault: locked"
          ;;
        status)
          if mountpoint -q "$mount"; then
            echo "vault: open at $mount"
            df -h --output=size,used,avail,pcent "$mount" | tail -n1
          elif [ -e "$mapper" ]; then
            echo "vault: unlocked but not mounted"
          else
            echo "vault: locked"
          fi
          ;;
        *)
          echo "usage: vault [open|close|status]" >&2
          exit 1
          ;;
      esac
    '';
  };
in
{
  # systemd's cryptsetup generator turns this into a unit that runs after the
  # root is mounted, which is where the keyfile lives. `discard` matches the
  # root pool's allowDiscards.
  #
  # vault is noauto, so nothing opens it at boot. The entry is there for
  # udisks: unlocking from the file manager then uses the same mapper name
  # (/dev/mapper/vault) as the vault script instead of luks-<uuid>.
  environment.etc.crypttab.text = ''
    backup /dev/disk/by-uuid/${backupUuid} ${backupKeyFile} luks,discard
    vault /dev/disk/by-uuid/${vaultUuid} none luks,discard,noauto
  '';

  # nofail plus a short device timeout: a backup volume that fails to unlock is
  # a thing to look into over coffee, not a reason to drop to an emergency
  # shell.
  fileSystems."/backup" = {
    device = "/dev/mapper/backup";
    fsType = "btrfs";
    options = btrfsOpts ++ [
      "noexec"
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  # Never mounted at boot (noauto). Declared so the file manager shows the
  # vault while it is open (gvfs hides mounts outside /media, /run/media and
  # $HOME unless fstab says x-gvfs-show), and so udisks mounts it at /vault
  # rather than /run/media. x-udisks-auth lets udisks mount a non-`user` fstab
  # entry after an admin prompt (skipped for the vault by the rule below).
  fileSystems.${vaultMount} = {
    device = "/dev/mapper/vault";
    fsType = "btrfs";
    options = btrfsOpts ++ [
      "noauto"
      "nofail"
      "x-gvfs-show"
      "x-gvfs-name=Vault"
      "x-udisks-auth"
    ];
  };

  # Opening the vault from the file manager or the vault script (both go
  # through udisks) otherwise needs the admin password
  # twice on top of the LUKS passphrase: udisks treats a crypttab device as a
  # system device (encrypted-unlock-system), and mounting the x-udisks-auth
  # fstab entry is a separate action (filesystem-fstab). polkit keeps an auth
  # per action, so one prompt doesn't cover the other. The passphrase is what
  # guards the data, so let the local, active user skip both. Both are pinned
  # to the vault's UUIDs: udisks also checks filesystem-fstab when unmounting
  # any non-`user` fstab entry, not only x-udisks-auth ones. UUIDs can be
  # forged, so the unlock is also pinned to a non-removable drive: a USB stick
  # carrying a LUKS header with the vault's UUID still gets the admin prompt.
  # Once that unlock is pinned, the fstab check needs no drive pin of its own.
  security.polkit.extraConfig = ''
    polkit.addRule(function (action, subject) {
      if (subject.user !== "${config.prefs.user.name}" || !subject.local || !subject.active) {
        return polkit.Result.NOT_HANDLED;
      }
      if (action.id === "org.freedesktop.udisks2.encrypted-unlock-system" &&
          action.lookup("id.uuid") === "${vaultUuid}" &&
          action.lookup("drive.removable") === "false") {
        return polkit.Result.YES;
      }
      if (action.id === "org.freedesktop.udisks2.filesystem-fstab" &&
          action.lookup("id.uuid") === "${vaultFsUuid}") {
        return polkit.Result.YES;
      }
      return polkit.Result.NOT_HANDLED;
    });
  '';

  # /vault is never mounted at boot, make it unwritable.
  systemd.tmpfiles.rules = [
    "d ${vaultMount} 0555 root root -"
  ];

  environment.systemPackages = [
    vault
    pkgs.cryptsetup # for luksHeaderBackup, luksAddKey
  ];
}
