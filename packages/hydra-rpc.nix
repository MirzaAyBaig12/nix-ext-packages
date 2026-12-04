/*
  hydra-rpc reports Hydra/Wine/UMU games to Discord through arRPC (Yapfast,
  Vesktop, ArmCord, ...). It detects a running game's .exe in /proc, maps it to
  Discord's detectable-applications database, and sends SET_ACTIVITY.

  Upstream ships one dependency-free Python file (the repo's `hydra-rpc` is the
  generated bundle). Fetch that file at a pinned commit instead of the whole
  repo: the .desktop/.service files assume /usr/local/bin, and Home Manager
  provides the user unit instead.

  Upstream has no tagged releases, so scripts/update.sh skips this file. Bump
  `rev`, `version` and `hash` by hand:

    rev=$(git ls-remote https://github.com/skypetroller/hydra-rpc HEAD | cut -f1)
    curl -fsSL "https://raw.githubusercontent.com/skypetroller/hydra-rpc/$rev/hydra-rpc" -o /tmp/hydra-rpc
    grep '^SCRIPT_VERSION' /tmp/hydra-rpc
    nix hash file --type sha256 --sri /tmp/hydra-rpc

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

stdenv.mkDerivation (finalAttrs: {
  pname = "hydra-rpc";
  version = "1.2.4";

  src = fetchurl {
    url = "https://raw.githubusercontent.com/skypetroller/hydra-rpc/6f913f85dc3b49386c75e9a7607121b9a332202f/hydra-rpc";
    hash = "sha256-v9sV5nYN8V9GGQsXrCMEfEq3V09Y+z+wMP/jNO4iGaw=";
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
})
