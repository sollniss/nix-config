{ config, ... }:
let
  inherit (config.prefs.nixos) hostname self;
in
{
  networking = {
    # The name the topology gives this host (globals/network.nix), which is
    # its key there unless it sets another. A host the topology does not list
    # goes by what it calls itself.
    hostName = if self != null then self.name else hostname;
  };
}
