{
  description = "Pure stand-in for the private bonsly-private flake in CI";

  outputs = { ... }: {
    nixosModules = {
      common = { };
      muk = { };
      gardevoir = { };
    };

    homeModules = {
      common = { };
      muk = { };
      gardevoir = { };
    };
  };
}
