{
  # Every name the given services.nginx.virtualHosts answer to: each vhost's
  # server name (its attribute name unless serverName is set) and its aliases.
  vhostNames =
    virtualHosts:
    builtins.concatLists (
      builtins.attrValues (
        builtins.mapAttrs (
          name: vhost:
          [ (if vhost.serverName != null then vhost.serverName else name) ] ++ vhost.serverAliases
        ) virtualHosts
      )
    );
}
