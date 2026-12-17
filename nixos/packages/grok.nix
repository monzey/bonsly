{ stdenvNoCC, fetchurl, zstd }:

# Official static binary. The installer publishes it as a zstd blob at a
# versioned URL; nothing to patch.
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "grok";
  version = "1.0.112";

  src = fetchurl {
    url = "https://x.ai/cli/grok-${finalAttrs.version}-linux-x86_64.zst";
    hash = "sha256-7eE8ezE2GzGhFRdHgQxN8tPld9Vd5GRkhjygPE+N9SE=";
  };

  nativeBuildInputs = [ zstd ];

  unpackPhase = ''
    runHook preUnpack
    zstd -d -c "$src" > grok
    runHook postUnpack
  '';

  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 grok "$out/bin/grok"
    runHook postInstall
  '';

  meta = {
    mainProgram = "grok";
    platforms = [ "x86_64-linux" ];
  };
})
