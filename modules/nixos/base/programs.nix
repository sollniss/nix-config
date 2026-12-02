{ config, lib, ... }:
let
  network = config.prefs.network;
  hostname = config.prefs.nixos.hostname;
  buildsLocally = !(network.hosts ? ${hostname}) || network.hosts.${hostname}.builder == null;
in
{
  # Don't need perl, rsync and strace.
  environment.defaultPackages = lib.mkForce [ ];

  programs.bash.enable = true;

  # Git is only needed on hosts that build locally.
  # Hosts with a remote builder are deployed to, not built on.
  programs.git.enable = buildsLocally;

  # The nh CLI comes from home-manager (base/programs.nix). The system keeps
  # the cleanup, since only a root `nh clean all` can drop system generations.
  # The timer doesn't need programs.nh.enable.
  programs.nh.clean = lib.mkIf buildsLocally {
    enable = true;
    extraArgs = "--keep-since 7d --keep 5";
  };
}
