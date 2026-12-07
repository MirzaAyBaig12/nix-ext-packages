{
  stdenvNoCC,
  python3,
  iproute2,
  makeWrapper,
}:

stdenvNoCC.mkDerivation {
  pname = "nix-rpc";
  version = "0.1.0";
  src = ./nix-rpc.py;
  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    install -Dm644 $src $out/share/nix-rpc/nix-rpc.py
    makeWrapper ${python3}/bin/python3 $out/bin/nix-rpc \
      --add-flags $out/share/nix-rpc/nix-rpc.py \
      --prefix PATH : ${iproute2}/bin
    runHook postInstall
  '';

  meta = {
    description = "Discord Rich Presence fallback for NixOS";
    platforms = [ "x86_64-linux" ];
    mainProgram = "nix-rpc";
  };
}
