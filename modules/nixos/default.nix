# Leaf modules are paths (the module system deduplicates by path, see
# hosted/default.nix); nested registries are imported so their entries can be
# addressed as attributes (desktops.cosmic, hosted.nas, ...).
{
  core = ./core;
  base = ./base;
  desktops = import ./desktops;
  hosted = import ./hosted;
  programs = import ./programs;
  services = import ./services;
  wsl = ./wsl.nix;
}
