/*
  Free Download Manager (FDM) from the official x86_64 .deb release.

  FDM ships a self-contained Qt 6 build under /opt/freedownloadmanager: the
  binary, Qt libraries, QML modules and plugins all live in its own lib/,
  plugins/ and qml/ directories (the upstream fdm.sh sets QT_PLUGIN_PATH,
  QML2_IMPORT_PATH and QT_QPA_PLATFORM_PLUGIN_PATH accordingly). Only the
  ordinary distro libraries (X11, xcb, Wayland, GL, GTK3, ...) are resolved
  from the system, so autoPatchelfHook is enough and no FHS env is needed.

  The bundled Qt SQL plugins for Oracle/Mimer/Firebird/MySQL/PostgreSQL/ODBC
  are dropped: FDM only uses SQLite, and those plugins would drag a database
  client into the closure (two of them aren't even packageable in nixpkgs).

  Upstream has no GitHub releases page; the .deb is served from a versionless
  https://files2.freedownloadmanager.org/6/latest/ URL. scripts/update.sh has
  a special case for it: it reads the SHA256 from FDM's download page, fetches
  the new .deb only when that changes, and takes `version` from the deb's
  control file.

  Keep `version`, the `url` and `hash` as plain strings for that updater.
*/
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  # native library dependencies of the bundled Qt build
  libxcb,
  libxcb-util,
  libxcb-cursor,
  libxcb-wm,
  libxcb-image,
  libxcb-keysyms,
  libxcb-render-util,
  libX11,
  libxkbcommon,
  wayland,
  libglvnd,
  libdrm,
  libva,
  libpulseaudio,
  brotli,
  libkrb5,
  zlib,
  zstd,
  glib,
  dbus,
  fontconfig,
  freetype,
  harfbuzz,
  gtk3,
  gdk-pixbuf,
  pango,
  atk,
  cairo,
  # tools FDM looks up in PATH at runtime
  ffmpeg-headless,
  bubblewrap,
  xdg-utils,
  cacert,
}:

let
  pname = "free-download-manager";
  version = "6.37.0.7199";

  src = fetchurl {
    url = "https://files2.freedownloadmanager.org/6/latest/freedownloadmanager.deb";
    hash = "sha256-cxPrK6cJbfULF1GQSQJN9wL57vCTOJ22C8Y6Z1O4+mA=";
  };

  # Upstream's fdm.sh points the Qt plugin/QML paths at $BASE_DIR; the wrapper
  # below does the same for the store path. FDM is a Qt Quick app, so the qml/
  # tree matters. libglvnd (not mesa) is enough for GL: NixOS supplies the
  # vendor driver at runtime.
  runtimeLibPath = lib.makeLibraryPath [ libglvnd ];
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    libxcb
    libxcb-util
    libxcb-cursor
    libxcb-wm
    libxcb-image
    libxcb-keysyms
    libxcb-render-util
    libX11
    libxkbcommon
    wayland
    libglvnd
    libdrm
    libva
    libpulseaudio
    brotli
    libkrb5
    zlib
    zstd
    glib
    dbus
    fontconfig
    freetype
    harfbuzz
    gtk3
    gdk-pixbuf
    pango
    atk
    cairo
    stdenv.cc.cc.lib
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out
    cp -a opt/freedownloadmanager $out/freedownloadmanager

    # FDM is an SQLite application; the bundled drivers for the other
    # databases only add optional closure weight.
    find $out/freedownloadmanager/plugins/sqldrivers -type f \
      ! -name 'libqsqlite.so' -delete

    # Keep upstream's desktop-id/appdata name so AppStream metadata matches.
    install -Dm644 usr/share/applications/freedownloadmanager.desktop \
      $out/share/applications/freedownloadmanager.desktop
    install -Dm644 usr/share/appdata/freedownloadmanager.appdata.xml \
      $out/share/metainfo/freedownloadmanager.appdata.xml
    install -Dm644 $out/freedownloadmanager/icon.png \
      $out/share/icons/hicolor/256x256/apps/freedownloadmanager.png

    substituteInPlace $out/share/applications/freedownloadmanager.desktop \
      --replace-fail 'Exec=/opt/freedownloadmanager/fdm' 'Exec=${pname}' \
      --replace-fail 'Icon=/opt/freedownloadmanager/icon.png' 'Icon=freedownloadmanager'

    runHook postInstall
  '';

  preFixup = ''
    makeWrapper $out/freedownloadmanager/fdm $out/bin/${pname} \
      --prefix LD_LIBRARY_PATH : "$out/freedownloadmanager/lib:${runtimeLibPath}" \
      --prefix QT_PLUGIN_PATH : "$out/freedownloadmanager/plugins" \
      --prefix QML_IMPORT_PATH : "$out/freedownloadmanager/qml" \
      --prefix QML2_IMPORT_PATH : "$out/freedownloadmanager/qml" \
      --set QT_QPA_PLATFORM_PLUGIN_PATH "$out/freedownloadmanager/plugins/platforms" \
      --prefix PATH : "${
        lib.makeBinPath [
          ffmpeg-headless
          bubblewrap
          xdg-utils
        ]
      }" \
      --set SSL_CERT_FILE "${cacert}/etc/ssl/certs/ca-bundle.crt" \
      --set NIX_SSL_CERT_FILE "${cacert}/etc/ssl/certs/ca-bundle.crt"
  '';

  meta = {
    description = "Free Download Manager, a download accelerator and organizer";
    homepage = "https://www.freedownloadmanager.org/";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
