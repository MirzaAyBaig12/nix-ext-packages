/*
  rt-PDF (offline PDF reader/editor for Linux) from the official source
  tarball release.

  The app is a Python + PySide6 desktop program. We install the source files
  verbatim, generate the application icon with the bundled logo.sh (which falls
  back to the built-in drawn icon when no logo asset is shipped), and launch it
  via a wrapped Python environment containing the required dependencies.

  Keep `version`, the GitHub-release `url` and `hash` as plain strings so
  scripts/update.sh can auto-bump it (tags are `v<version>`).
*/
{
  lib,
  stdenvNoCC,
  fetchurl,
  python3,
  qt6,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
}:

let
  pname = "rt-pdf";
  version = "0.4.0";

  src = fetchurl {
    url = "https://github.com/RydertHuGlIfE/rt-PDF/releases/download/v${version}/rt-PDF-v${version}.tar.gz";
    hash = "sha256-B6N2xGxYTbeVdx23ZDG1vWLy25wbpjFCBO6scfjOLjo=";
  };

  pythonEnv = python3.withPackages (ps: [
    ps.pyside6
    ps.pymupdf
    (ps.pypdf.overridePythonAttrs (old: {
      # rt-PDF needs encrypted-PDF support; nixpkgs splits crypto extras.
      propagatedBuildInputs = (old.propagatedBuildInputs or [ ]) ++ (ps.pypdf.optional-dependencies.crypto or [ ]);
    }))
    ps.pillow
    ps.pyhanko
  ]);
in
stdenvNoCC.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    makeWrapper
    copyDesktopItems
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    qt6.qtbase
  ];

  dontWrapQtApps = true;

  installPhase = ''
    runHook preInstall

    appDir=$out/share/rt-pdf
    mkdir -p "$appDir" $out/bin $out/share/icons/hicolor/256x256/apps

    cp -r . "$appDir/"

    # Generate the icon the same way the upstream installer does (offscreen Qt).
    QT_QPA_PLATFORM=offscreen \
      RT_PDF_PYTHON=${pythonEnv.interpreter} \
      bash "$appDir/logo.sh" "$appDir/logo.png"
    install -m 644 "$appDir/logo.png" $out/share/icons/hicolor/256x256/apps/rt-pdf.png

    makeWrapper ${pythonEnv.interpreter} $out/bin/rt-pdf \
      --add-flags "$appDir/main.py"

    runHook postInstall
  '';

  preFixup = ''
    wrapQtApp "$out/bin/rt-pdf"
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "rt-pdf";
      exec = "rt-pdf %f";
      icon = "rt-pdf";
      desktopName = "rt-PDF";
      comment = "Read, study and annotate PDF documents";
      categories = [ "Office" "Viewer" ];
      mimeTypes = [ "application/pdf" ];
      terminal = false;
      startupNotify = true;
    })
  ];

  meta = {
    description = "Offline PDF reader and editor for Linux";
    homepage = "https://github.com/RydertHuGlIfE/rt-PDF";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
    mainProgram = "rt-pdf";
  };
}
