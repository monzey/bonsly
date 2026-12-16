{
  description = "Pure stand-in for the private Meloetta flake in CI";

  outputs = _: {
    packages.x86_64-linux.default = builtins.derivation {
      name = "meloetta-ci-stub";
      system = "x86_64-linux";
      builder = "/bin/sh";
      args = [ "-c" "mkdir -p $out" ];
    };
  };
}
