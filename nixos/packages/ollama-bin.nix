{
  stdenv,
  fetchurl,
  zstd,
}:

# The channel's ollama-cuda is older than the models in ~/.ollama and is
# compiled from source. This is the upstream CUDA archive verified on the
# RTX 4060. libcuda comes from the host driver, not from the archive.
stdenv.mkDerivation (finalAttrs: {
  pname = "ollama";
  version = "0.40.22";

  src = fetchurl {
    url = "https://github.com/ollama/ollama/releases/download/v${finalAttrs.version}/ollama-linux-amd64.tar.zst";
    sha256 = "1hjbikkifm5ri31fhsyxd3qfd1xb8lgjgv6xyigssf2jzx1zyib1";
  };

  nativeBuildInputs = [ zstd ];

  # The archive contains bin/ and lib/ at the top level.
  sourceRoot = ".";

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -a bin lib $out/
    runHook postInstall
  '';

  meta.mainProgram = "ollama";
})
