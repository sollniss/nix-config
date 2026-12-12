# Plain values and functions, exported from the flake as `lib` and reached
# from modules and hosts alike as inputs.self.lib. Nothing in here is a module.
{
  nginx = import ./nginx.nix;
  sandbox = import ./sandbox.nix;
  syncthing = import ./syncthing.nix;
}
