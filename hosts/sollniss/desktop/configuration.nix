{
  inputs,
  config,
  globals,
  pkgs,
  ...
}:
let
  nixosModules = with inputs.self.modules.nixos; [
    core
    base

    desktops.cosmic

    services.docker
    # Ports for the Syncthing peer in ./home.nix.
    services.syncthing-firewall

    programs.protonvpn
  ];
in
{
  imports = nixosModules;

  system.stateVersion = "25.05";

  environment.etc."machine-id".text = "221dd93f87d143cdba4f1690f6d4a1f6\n";

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Use latest kernel.
  boot.kernelPackages = pkgs.linuxPackages_latest; # Can cause nvidia driver build to fail.

  #hardware.keyboard.qmk.enable = true;
  #services.udev.packages = [pkgs.via];

  environment.systemPackages = with pkgs; [
    lutris
    gamemode
    # Development branch: 11.3 added EnableMouseInPointer, without which
    # Unity 6 games (new Input System) get no mouse input. Every variant from
    # base up has both the Wayland and X11 drivers (waylandFull drops X11).
    # Switch to stableFull once 12.0 lands.
    wineWow64Packages.unstableFull
    winetricks
  ];

  services.printing.enable = true;

  # Firmware updates.
  services.fwupd.enable = true;

  # /tmp in RAM.
  boot.tmp.useTmpfs = true;

  # NAS share on the pi, over NFSv4. NFS carries numeric ids, so the group
  # gets the gid the share is owned by there.
  users.groups.nas.gid = globals.nas.id;
  users.users.${config.prefs.user.name}.extraGroups = [ "nas" ];

  fileSystems."/mnt/nas" = {
    device = "${globals.network.hosts.raspberrypi.ip}:/srv/nas";
    fsType = "nfs";
    options = [
      "nfsvers=4.2"
      "x-systemd.automount" # mount on first access, not at boot
      "x-systemd.mount-timeout=10s" # don't hang forever
      "x-systemd.idle-timeout=10min"
      "noauto" # so a missing pi never holds up boot
      "_netdev" # it is a network filesystem
      # Media and documents only.
      "nosuid"
      "nodev"
      "noexec"
      # COSMIC Files can't mount the gvfs volume while only
      # the autofs trigger is there, and it shows a remote
      # mount by its file:// URI.
      # The sidebar gets a plain
      # path favorite in ./home.nix instead, and opening
      # that triggers the automount.
      # "x-gvfs-show"
      # "x-gvfs-name=NAS"
    ];
  };

  home-manager.users.${config.prefs.user.name} = {
    imports = [
      ./home.nix
    ];
  };
}
