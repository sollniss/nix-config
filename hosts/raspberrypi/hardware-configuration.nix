{ lib, pkgs, ... }:
let
  # Every subvolume of the external SSD mounts the same device.
  # nosuid/nodev/noexec everywhere: every binary on this host comes from
  # /nix/store, so nothing on this disk ever needs to be executed.
  # Compression is per subvolume.
  ssd = subvol: extraOptions: {
    device = "/dev/disk/by-uuid/65cf1d59-f7cd-4de2-9b8f-41cfb021c92e";
    fsType = "btrfs";
    options = [
      "subvol=${subvol}"
      "noatime"
      "nosuid"
      "nodev"
      "noexec"
      "nofail"
      "x-systemd.device-timeout=10"
    ]
    ++ extraOptions;
  };
in
{
  # Use extlinux as bootloader since there is no GRUB on the Pi.
  boot.loader.grub.enable = false;
  boot.loader.generic-extlinux-compatible.enable = true;

  # Device tree for Pi 4.
  hardware.deviceTree.filter = "bcm2711-rpi-*.dtb";

  # Serial console on the PL011 UART (GPIO 14/15) plus the HDMI console.
  # These values are from nixpkgs' sd-image-aarch64.nix and seem useful.
  boot.kernelParams = [
    "console=ttyAMA0,115200n8"
    "console=tty0"
  ];

  # Essential kernel modules for Pi 4.
  boot.initrd.availableKernelModules = [
    "pcie-brcmstb"
    "reset-raspberrypi"
    "xhci_pci" # USB 3.0
    "usbhid"
  ];

  prefs.nixos.interface = "end0";

  nixpkgs.hostPlatform = "aarch64-linux";

  # Broadcom WiFi/Bluetooth firmware, for this board only.
  # mkForce because hardware.enableAllHardware turns it on unconditionally,
  # and ./sd-image.nix sets that for the image build.
  hardware.enableRedistributableFirmware = lib.mkForce false;
  hardware.firmware = [ pkgs.raspberrypiWirelessFirmware ];

  # The two partitions the image builder writes, addressed by the labels it
  # gives them (sdImage.rootVolumeLabel / sdImage.firmwarePartitionName).
  fileSystems."/" = {
    device = "/dev/disk/by-label/NIXOS_SD";
    fsType = "ext4";
    # The store lives here, which rules out noexec. But it never holds setuid
    # files (the wrappers live on the /run/wrappers tmpfs) or device nodes
    # (/dev is its own devtmpfs), so nosuid and nodev cost nothing.
    options = [
      "noatime"
      "nosuid"
      "nodev"
    ];
  };

  # Holds config.txt, u-boot and the .dtb files the firmware reads before the
  # kernel exists. noauto because nothing at runtime needs it: extlinux writes
  # its config to /boot on the root partition. Mount it by hand to change
  # anything the GPU firmware reads at power-on; root-only and nothing on it
  # executable while it is.
  #
  # mkForce because the image builder (./sd-image.nix) defines its own options
  # for this mount, and the lists would otherwise merge.
  #
  # Changing these options breaks the next switch: switch-to-configuration
  # queues a remount of every fstab entry whose options changed, but an
  # unmounted noauto mount has no loaded unit, so its lookup fails and the
  # switch aborts after it has already stopped the changed services (DNS
  # included). Deploy such a change with `boot` and reboot, or mount the
  # partition first so its unit is loaded.
  fileSystems."/boot/firmware" = {
    device = "/dev/disk/by-label/FIRMWARE";
    fsType = "vfat";
    options = lib.mkForce [
      "nofail"
      "noauto"
      "nosuid"
      "nodev"
      "noexec"
      "umask=0077"
    ];
  };

  # A world-writable tmpfs every service can reach. Postgres keeps its dynamic
  # shared memory here, which needs no exec; nothing else uses it.
  boot.specialFileSystems."/dev/shm".options = [ "noexec" ];

  boot.supportedFilesystems = {
    # External SSD.
    btrfs = true;

    # profiles/base.nix, which ./sd-image.nix drags in for the image build,
    # defaults this on. Nothing here uses ZFS.
    zfs = false;
  };

  # Clients write whatever they like into this share, over a protocol with no
  # notion of unix permissions. None of it may ever become something this host
  # will execute: the noexec in the ssd helper above matters most here.
  fileSystems."/srv/nas" = ssd "nas" [ "compress=zstd" ];

  # The SSD's top level, holding the subvolumes above plus btrbk's snapshot
  # directory. Mounted outside /srv/nas so snapshots never appear in the SMB
  # share (and cannot be touched over it).
  fileSystems."/mnt/pool" = ssd "/" [ "compress=zstd" ];

  # Immich's own storage (thumbnails, transcoded video, database backups, etc)
  fileSystems."/var/lib/immich" = ssd "immich" [ "compress=zstd" ];

  # Navidrome's own storage (SQLite database plus cover-art and transcode cache).
  fileSystems."/var/lib/navidrome" = ssd "navidrome" [ "compress=zstd" ];

  # Stump's own storage (SQLite database plus thumbnail cache).
  fileSystems."/var/lib/stump" = ssd "stump" [ "compress=zstd" ];

  # A copy-on-write filesystem and a database that rewrites pages in place
  # fragment each other badly, so this cluster wants NOCOW. Deliberately NOT
  # done with a nodatacow mount option: btrfs applies the filesystem-specific
  # options from whichever subvolume mounts first, and every mount of this disk
  # already reports the same superblock (compress=zstd:3, full CoW). A
  # nodatacow here would be silently ignored. Only the VFS options below
  # (nosuid/nodev/noexec/noatime) are genuinely per-mount.
  #
  # NOCOW is therefore the +C attribute on the subvolume root, set by the
  # tmpfiles rule below (the `h` type is chattr). Files created inside inherit
  # it, and NOCOW files are never compressed, which also sidesteps the inherited
  # zstd. tmpfiles-setup is part of sysinit.target, so on a fresh install the
  # flag is in place before postgresql.service runs initdb. It does not convert
  # files that already exist, which is why ordering matters for a manual
  # restore: the cluster must be copied in *after* the flag is set, never moved
  # in beside it.
  #
  # nofail is safe here despite the usual worry that Postgres would initdb a
  # blank cluster onto the bare SD-card directory: the upstream module already
  # sets RequiresMountsFor on its dataDir, which systemd resolves to this mount
  # unit, so postgresql.service refuses to start rather than start empty.
  fileSystems."/var/lib/postgresql" = ssd "postgresql" [ ];
  systemd.tmpfiles.settings.postgresql-nocow."/var/lib/postgresql".h.argument = "+C";

  # Immich's Redis.
  # No chattr +C here, unlike the Postgres subvolume above. Redis does not
  # rewrite pages in place — BGSAVE writes a fresh temp file and renames it over
  # dump.rdb — so every save allocates new extents anyway. That is exactly the
  # pattern copy-on-write and compression handle well.
  fileSystems."/var/lib/redis-immich" = ssd "redis-immich" [ "compress=zstd" ];

  # Postgres gets this guard for free from the upstream module; Redis does not,
  # and without it a missing SSD is silent rather than loud: StateDirectory=
  # would recreate /var/lib/redis-immich on the SD card, Redis would come up on
  # an empty dump.rdb, and the host would quietly go back to hammering the card
  # while the copy on the SSD went stale. Fail closed instead. Nothing is lost
  # by doing so — this Redis holds Immich's job queue, which is derived state
  # rebuilt from Postgres, and Postgres is on the same disk and already refuses
  # to start without it.
  systemd.services.redis-immich.unitConfig.RequiresMountsFor = [ "/var/lib/redis-immich" ];

  # Detects bit rot early rather than at restore time, which is the entire reason
  # for putting the share on btrfs. Scrub works at the filesystem level, so the
  # one entry below covers every subvolume on this disk. Reads the whole disk,
  # so keep it off-peak.
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/srv/nas" ];
  };

  # Enable TRIM on the SSD. The RTL9210B bridge in the enclosure supports the
  # SCSI UNMAP command (Logical Block Provisioning VPD reports LBPU=1), but
  # READ CAPACITY(16) reports lbpme=0, so Linux's sd driver defaults to
  # provisioning_mode=full and disables discard. Forcing "unmap" is safe here
  # precisely because LBPU=1 is confirmed; verified on this hardware (fstrim
  # trims the full 465 GiB cleanly, no bus resets). Matches on the USB IDs, so
  # the powered-hub hop in the chain does not defeat it.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="scsi_disk", \
      ATTRS{idVendor}=="0bda", ATTRS{idProduct}=="9210", \
      ATTR{provisioning_mode}="unmap"
  '';

  # btrfs caps each async UNMAP at max_discard_size (64 MiB) and rate-limits
  # to iops_limit, where fstrim issues them at the device's discard_max_bytes (4 GiB)
  # back to back.
  #
  # fstrim stays as the catch-up sweep, because async discard only ever sees
  # extents freed since the mount and its queue is not guaranteed to drain on
  # unmount, so every reboot strands whatever was pending. Monthly rather than
  # weekly: async handles the steady state now, this share is append-mostly.
  # Worth revisiting if the pool passes ~70% full,
  # where trimming starts to matter for write amplification again.
  services.fstrim = {
    enable = true;
    interval = "monthly";
  };
}
