{ stdenvNoCC, fetchurl }:

# The npm platform package ships codex with its companions (code-mode host,
# bwrap, rg). The GitHub release archive only contains the codex binary.
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.177.4";

  src = fetchurl {
    url = "https://registry.npmjs.org/@openai/codex/-/codex-${finalAttrs.version}-linux-x64.tgz";
    hash = "sha256-WeGjnCb++nncdXqqoL3LVBbWiwyyfw+BC2P2U8NwkYI=";
  };

  # Static musl binaries: nothing to patch.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec" "$out/bin"
    cp -r vendor/x86_64-unknown-linux-musl "$out/libexec/codex"
    ln -s "$out/libexec/codex/bin/codex" "$out/bin/codex"
    runHook postInstall
  '';

  meta = {
    mainProgram = "codex";
    platforms = [ "x86_64-linux" ];
  };
})
