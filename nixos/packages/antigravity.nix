{ stdenv, fetchurl, autoPatchelfHook, glibc }:

# Official glibc build. The command sandbox re-execs /proc/self/exe inside a
# mount namespace that cannot see /lib64 or nix-ld, so the interpreter has to
# be the nixpkgs dynamic linker. The object id in the URL is part of the
# published manifest; the hash locks that object.
stdenv.mkDerivation (finalAttrs: {
  pname = "antigravity-cli";
  version = "1.5.32";

  src = fetchurl {
    url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${finalAttrs.version}-6473668667244544/linux-x64/cli_linux_x64.tar.gz";
    hash = "sha256-4n6+UEng3THV1zQKwCN14VysyJLoeQUDQ60kRv+zWls=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ glibc ];

  # The archive is a single file, which the default unpacker rejects.
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    tar -xOf "$src" antigravity > agy
    install -Dm755 agy "$out/bin/agy"
    runHook postInstall
  '';

  meta = {
    mainProgram = "agy";
    platforms = [ "x86_64-linux" ];
  };
})
