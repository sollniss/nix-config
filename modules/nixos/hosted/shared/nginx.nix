# Shared front-end for the web services hosted here (SOGo, Immich, ...).
#
# Imported by every module that adds a virtual host, so the hardening and the
# firewall rules below are stated once instead of once per service. Everything
# is keyed off services.nginx.enable, so it disappears with the last service
# that turns nginx on.
{
  config,
  globals,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  network = globals.network;

  # The nftables allowlist (prefs.hosted.subnetOnlyPorts below), restated at
  # the HTTP layer: loopback plus every known subnet, so a firewall change
  # alone cannot expose a vhost.
  allowed = [
    "127.0.0.1"
    "::1"
  ]
  ++ network.cidrs4
  ++ network.cidrs6;
  allowRules = lib.concatMapStringsSep "\n" (c: "allow ${c};") allowed;

  tld = ".${globals.tld}";

  # Every name a vhost answers to under the made-up TLD (globals.tld).
  piNames = lib.filter (lib.hasSuffix tld) (
    inputs.self.lib.nginx.vhostNames config.services.nginx.virtualHosts
  );
in
{
  config = lib.mkIf config.services.nginx.enable {
    services.nginx = {

      recommendedOptimisation = true;
      recommendedGzipSettings = true;

      # Log through syslog so the access log lands in the journal instead of a
      # file.
      commonHttpConfig = ''
        access_log syslog:server=unix:/dev/log,nohostname combined;
      '';

      # The allowlist is inherited by every vhost and location,
      # but only those that carry no access directives of their
      # own: nginx replaces inherited allow/deny wholesale rather than
      # stacking them, so no location below this may ever say "allow all".
      # The assertion below turns any such directive into an eval failure.
      appendHttpConfig = ''
        ${allowRules}
        deny all;
      '';
    };

    # Guard the guarantee above: an allow/deny inside a vhost or location
    # would silently replace the inherited allowlist rather than add to it,
    # so fail the eval instead. The submodules have no dedicated access
    # options, so extraConfig is the only place such a directive can hide.
    assertions =
      let
        hasAccessDirective =
          s: builtins.any (l: builtins.match "[ \t]*(allow|deny)[ \t].*" l != null) (lib.splitString "\n" s);
        offenders = lib.concatLists (
          lib.mapAttrsToList (
            vhostName: vhost:
            lib.optional (hasAccessDirective vhost.extraConfig) "virtualHosts.\"${vhostName}\""
            ++ lib.concatLists (
              lib.mapAttrsToList (
                locName: loc:
                lib.optional (hasAccessDirective loc.extraConfig) "virtualHosts.\"${vhostName}\".locations.\"${locName}\""
              ) vhost.locations
            )
          ) config.services.nginx.virtualHosts
        );
      in
      [
        {
          assertion = offenders == [ ];
          message = ''
            nginx: allow/deny found in ${builtins.concatStringsSep ", " offenders}.
            Access directives in a vhost or location replace the http-level
            LAN/VPN allowlist (modules/nixos/hosted/shared/nginx.nix) instead of
            adding to it. Remove them; the allowlist is inherited.
          '';
        }
      ];

    # Only allow HTTP access from known subnets.
    prefs.hosted.subnetOnlyPorts.tcp = [ 80 ];

    # Resolve every .pi name a vhost answers to (photos.pi, music.pi, ...) to
    # this host for every client using the local resolver, so a service module
    # only has to name its vhost.
    prefs.hosted.dns.cloaking = lib.genAttrs piNames (_: config.prefs.nixos.self.ip);
  };
}
