# updater: newest
{
  lib,
  appimageTools,
  fetchurl,
  gamemode,
  mangohud,
}:

let
  pname = "hydra-launcher";
  version = "4.4.3";

  src = fetchurl {
    url = "https://github.com/hydralauncher/hydra/releases/download/v${version}/hydralauncher-${version}.AppImage";
    hash = "sha256-2NxZVH9U6tjem/yPz870q0gY86ccmqa6YemXbUXcPdE=";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;
  };
in
appimageTools.wrapType2 {
  inherit pname version src;

  # Hydra's GameMode/MangoHud toggles run inside this FHS env and check for
  # libgamemode*.so in `ldconfig -p`, `gamemoderun`, and `mangohud` on PATH.
  extraPkgs = _pkgs: [
    gamemode
    mangohud
  ];

  extraInstallCommands = ''
    install -Dm644 \
      ${appimageContents}/hydralauncher.desktop \
      $out/share/applications/Hydra-Launcher.desktop

    install -Dm644 \
      ${appimageContents}/usr/share/icons/hicolor/512x512/apps/hydralauncher.png \
      $out/share/icons/hicolor/512x512/apps/hydralauncher.png

    substituteInPlace $out/share/applications/Hydra-Launcher.desktop \
      --replace-fail 'Name=Hydra' 'Name=Hydra Launcher' \
      --replace-fail 'Exec=AppRun --no-sandbox %U' 'Exec=hydra-launcher %U'
  '';

  postInstall = ''
    ln -s $out/bin/hydralauncher $out/bin/hydra-launcher
  '';

  meta = {
    name = "Hydra Launcher";
    description = "Game launcher";
    homepage = "https://github.com/hydralauncher/hydra";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "hydra-launcher";
  };
}