{
  lib,
  stdenvNoCC,
  rustPlatform,
  makeWrapper,
  lazygit ? null,
  bash,
  bubblewrap,
  coreutils,
  findutils,
  git,
  gnugrep,
  gnused,
  hyprland,
  jq,
  python3,
  util-linux,
  wl-clipboard,
}: let
  codex = rustPlatform.buildRustPackage {
    pname = "openvide-codex";
    version = "0.1.0";
    src = lib.fileset.toSource {
      root = ../codex;
      fileset = lib.fileset.unions [
        ../codex/Cargo.toml
        ../codex/Cargo.lock
        ../codex/src
        ../codex/tests
      ];
    };
    cargoLock.lockFile = ../codex/Cargo.lock;
  };

  runtimeDeps = [
    bash
    bubblewrap
    coreutils
    findutils
    git
    gnugrep
    gnused
    hyprland
    jq
    python3
    util-linux
    wl-clipboard
  ];

  package = stdenvNoCC.mkDerivation {
    pname = "openvide";
    version = "0.1.0";
    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions [
        ../scripts
        ../profiles
      ];
    };
    nativeBuildInputs = [makeWrapper];
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/share/openvide/bin" "$out/bin"
      cp -r scripts profiles "$out/share/openvide/"
      chmod +x "$out/share/openvide/scripts/"*.sh
      ln -s ${codex}/bin/openvide-codex "$out/share/openvide/bin/openvide-codex"
      ln -s ${codex}/bin/openvide-claude "$out/share/openvide/bin/openvide-claude"
      ${lib.optionalString (lazygit != null) ''
        ln -s ${lazygit}/bin/lazygit "$out/share/openvide/bin/lazygit"
      ''}
      makeWrapper "$out/share/openvide/scripts/openvide.sh" "$out/bin/openvide" \
        --prefix PATH : "${lib.makeBinPath runtimeDeps}"
      runHook postInstall
    '';
  };
in {
  inherit codex package;
}
