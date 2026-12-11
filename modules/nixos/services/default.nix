# Paths, not `import`ed values: the module system deduplicates modules by path,
# so a service module may import a sibling (feishin imports ./navidrome.nix)
# that a host also lists from here without it being applied twice.
#
# Only what a host picks is listed. The modules under ./shared (nginx,
# postgres, secrets) are pulled in by the services that need them.
{
  dhcp = ./dhcp.nix;
  dnscrypt = ./dnscrypt.nix;
  docker = ./docker.nix;
  feishin = ./feishin.nix;
  immich = ./immich.nix;
  nas = ./nas.nix;
  navidrome = ./navidrome.nix;
  slaac = ./slaac.nix;
  sogo = ./sogo.nix;
  ssh = ./ssh.nix;
  stump = ./stump.nix;
  syncthing = ./syncthing.nix;
  wireguard = ./wireguard.nix;
}
