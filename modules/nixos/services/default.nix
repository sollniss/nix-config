# System services a host runs for itself, as opposed to the ones it hosts for
# the network (../hosted). Paths, not `import`ed values, see ../hosted.
{
  docker = ./docker.nix;
  # The system half of the home-manager Syncthing peer.
  syncthing-firewall = ./syncthing-firewall.nix;
}
