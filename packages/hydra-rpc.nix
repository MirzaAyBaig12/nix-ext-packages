/*
  hydra-rpc reports Hydra/Wine/UMU games to Discord through arRPC (Yapfast,
  Vesktop, ArmCord, ...). It detects a running game's .exe in /proc, maps it to
  Discord's detectable-applications database, and sends SET_ACTIVITY.

  Upstream ships one dependency-free Python file (the repo's `hydra-rpc` is the
  generated bundle). Fetch that file at a pinned commit instead of the whole
  repo: the .desktop/.service files assume /usr/local/bin, and Home Manager
  provides the user unit instead.

  Upstream publishes GitHub releases (v1.2.x) with a `hydra-rpc` asset, which is
  byte-identical to the file at the tag. scripts/update.sh bumps `version` and
  `hash` automatically, so keep:
    - `version = "x.y.z";` as a plain string in the `let` below
    - the `url` pointing at .../releases/download/v${version}/hydra-rpc
    - `hash = "...";` right next to the url

  `--update` is intentionally left alone: it rewrites the running script in
  place, which is impossible (and wrong) for a Nix store path. Update through
  the flake instead.
*/
{
  lib,
  stdenv,
  fetchurl,
  python3,
  makeWrapper,
}:

let
  version = "1.2.6";
in
stdenv.mkDerivation {
  pname = "hydra-rpc";
  inherit version;

  src = fetchurl {
    url = "https://github.com/skypetroller/hydra-rpc/releases/download/v${version}/hydra-rpc";
    hash = "sha256-RZL3XMBApIth2eqg6yAepJxr3AOxSQbksdodTBvWTeY=";
  };

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    install -Dm644 $src $out/share/hydra-rpc/hydra-rpc
    makeWrapper ${python3}/bin/python3 $out/bin/hydra-rpc \
      --add-flags "$out/share/hydra-rpc/hydra-rpc"
    runHook postInstall
  '';

  meta = {
    description = "Discord Rich Presence for Hydra/Wine/UMU games via arRPC";
    homepage = "https://github.com/skypetroller/hydra-rpc";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "hydra-rpc";
  };
}
