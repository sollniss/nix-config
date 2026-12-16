# The services a host can host for the network. Importing one switches it on;
# there is no separate enable switch. Each module declares its own settings
# under prefs.hosted.<service>.
#
# Paths, not `import`ed values: the module system deduplicates modules by path,
# so a module may import a sibling (feishin imports ./navidrome.nix) that a
# host also lists from here without it being applied twice.
#
# Only what a host picks is listed. The modules under ./shared (nginx,
# postgres, secrets) are pulled in by the services that need them.
{
  dhcp = ./dhcp.nix;
  dnscrypt = ./dnscrypt.nix;
  dynv6 = ./dynv6.nix;
  feishin = ./feishin.nix;
  immich = ./immich.nix;
  landing = ./landing.nix;
  nas = ./nas.nix;
  navidrome = ./navidrome.nix;
  slaac = ./slaac.nix;
  sogo = ./sogo.nix;
  ssh = ./ssh.nix;
  stump = ./stump.nix;
  syncthing = ./syncthing.nix;
  wireguard = ./wireguard.nix;
}
