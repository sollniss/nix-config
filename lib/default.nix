# Plain values and functions, exported from the flake as `lib` and reached
# from modules and hosts alike as inputs.self.lib. Nothing in here is a module.
{
  sandbox = import ./sandbox.nix;
}
