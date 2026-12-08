/*
  Tauridium (lightweight Tauri/Ferdium-style web app hub) from the official
  x86_64 .deb release.

  The deb ships a single dynamically linked Tauri binary (/usr/bin/tauridium:
  ELF interpreter /lib64/ld-linux-x86-64.so.2, needs GTK3 + WebKitGTK 4.1 +
  libsoup3) plus its desktop entry and icons. Unlike the FHS-env deb packages
  in this repo (iloader, openidea, prism), it links against normal distro
  libraries and does not spawn generic Linux binaries, so autoPatchelfHook is
  enough. wrapGAppsHook3 supplies the GTK/GDK-Pixbuf/GIO environment and
  libayatana-appindicator is added to LD_LIBRARY_PATH because the tray support
  dlopens it at runtime instead of linking against it.

  For scripts/update.sh to auto-bump it, keep `version`, the GitHub-release
  `url` and `hash` as plain strings (tags are `v<version>`).

  Tauridium has a self-updater; it can't replace anything in the read-only
  store, so update this package instead.
*/
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  wrapGAppsHook3,
  gtk3,
  gdk-pixbuf,
  cairo,
  pango,
  glib,
  glib-networking,
  dbus,
  libsoup_3,
  webkitgtk_4_1,
  libayatana-appindicator,
}:

let
  pname = "tauridium";
  version = "1.0.14";

  src = fetchurl {
    url = "https://github.com/Akkitto/Tauridium/releases/download/v${version}/tauridium-${version}-linux-x64.deb";
    hash = "sha256-k1m8o4mIMUkxD6z54zLHiE3ZbY18u2hS28GJBP6xxbs=";
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    wrapGAppsHook3
  ];

  buildInputs = [
    gtk3
    gdk-pixbuf
    cairo
    pango
    glib
    glib-networking
    dbus
    libsoup_3
    webkitgtk_4_1
    libayatana-appindicator
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -a usr/. $out/
    runHook postInstall
  '';

  preFixup = ''
    # Tauri's tray support dlopens the AppIndicator library.
    gappsWrapperArgs+=(
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libayatana-appindicator ]}
    )
  '';

  meta = {
    description = "Lightweight Tauri web app hub compatible with Ferdium";
    homepage = "https://github.com/Akkitto/Tauridium";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
