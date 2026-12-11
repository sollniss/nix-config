# Shared PostgreSQL cluster for the services hosted here (SOGo, Immich, ...).
{ config, lib, ... }:
{
  config = lib.mkIf config.services.postgresql.enable {
    # No TCP listener: every client here connects over the unix socket.
    services.postgresql.settings.listen_addresses = lib.mkForce "";

    # With no TCP listener, the cluster needs no network stack at all. Clients
    # still reach it: a unix socket in the filesystem works across network
    # namespaces.
    systemd.services.postgresql.serviceConfig.PrivateNetwork = true;
  };
}
