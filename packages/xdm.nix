/*
  Xtreme Download Manager (XDM 9) from the official .deb.

  This is a jpackage-style bundle: a small launcher plus a bundled JRE and app
  archive under /opt/xdm-app. The launcher resolves its app dir from /proc/self/exe
  ($APPDIR in xdm-app.cfg), so it is run unpatched from the deb's original layout
  inside an FHS env. The bundled libs use $ORIGIN rpaths; the remaining X11/GTK/
  ALSA libs come from targetPkgs below.

  XDM 9 does not use a native messaging host: its browser extensions talk to a
  loopback HTTP server on port 8597 (see xdm.integration.BrowserIntegration).

  For scripts/update.sh to auto-bump it, keep `version`, `url` and `hash` as plain
  strings and the url on the GitHub release pattern below (tags are `<version>`,
  without a `v` prefix).
*/
{
  lib,
  stdenvNoCC,
  fetchurl,
  dpkg,
  buildFHSEnv,
  writeShellScript,
  gtk3,
  gsettings-desktop-schemas,
}:

let
  pname = "xtreme-download-manager";
  version = "9.0.12";

  src = fetchurl {
    url = "https://github.com/subhra74/xdm/releases/download/${version}/xdm-app_${version}_amd64.deb";
    hash = "sha256-upCZ/ovssxbhf53n6yQIb4Olc6LdRNGcqNEtfsXJePE=";
  };

  # The deb's payload, untouched (including the bundled JRE under /opt).
  unwrapped = stdenvNoCC.mkDerivation {
    pname = "${pname}-unwrapped";
    inherit version src;

    nativeBuildInputs = [ dpkg ];

    dontConfigure = true;
    dontBuild = true;
    # Run as shipped inside the FHS env: no patchelf, no stripping.
    dontFixup = true;

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb -x $src .
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r opt usr $out/
      runHook postInstall
    '';
  };
in
buildFHSEnv {
  inherit pname version;

  targetPkgs =
    pkgs: with pkgs; [
      # libs the bundled launcher/JRE link against (the deb's Depends)
      gtk3
      libX11
      libXext
      libXrender
      libXtst
      libXi
      libxkbcommon
      wayland
      alsa-lib
      freetype
      fontconfig
      zlib
      stdenv.cc.cc.lib
      # Java2D / webview rendering, fonts, icons
      libGL
      libglvnd
      mesa
      dejavu_fonts
      adwaita-icon-theme
      hicolor-icon-theme
      shared-mime-info
      cacert
      # video downloads / media muxing (XDM otherwise asks for a path in Settings)
      ffmpeg
      yt-dlp
      xdg-utils
    ];

  runScript = writeShellScript "xtreme-download-manager-run" ''
    # GTK file dialogs abort without the gtk3 / desktop gsettings schemas
    export XDG_DATA_DIRS="${gtk3}/share/gsettings-schemas/${gtk3.name}:${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}:/usr/share:''${XDG_DATA_DIRS:-}"
    # Keep the deb's layout so the jpackage launcher finds its runtime and app archive.
    exec ${unwrapped}/opt/xdm-app/bin/xdm-app "$@"
  '';

  extraInstallCommands = ''
    mkdir -p $out/share/icons
    cp -r ${unwrapped}/usr/share/icons/hicolor $out/share/icons/

    # absolute Exec: some compositors (kwin) don't resolve a bare Exec via PATH
    mkdir -p $out/share/applications
    cat > $out/share/applications/xdm-app.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=Xtreme Download Manager - XDM
    GenericName=Download Manager
    Comment=Download accelerator and video downloader
    Exec=$out/bin/xtreme-download-manager %U
    Icon=xdm-app
    Terminal=false
    Categories=Network;FileTransfer;
    Keywords=download;accelerator;video;hls;dash;
    MimeType=x-scheme-handler/xdm-app;x-scheme-handler/magnet;application/x-bittorrent;
    StartupNotify=false
    StartupWMClass=xdm-app-AppMain
    EOF
  '';

  passthru = { inherit unwrapped; };

  meta = {
    description = "Fast download accelerator and video downloader (XDM 9)";
    homepage = "https://xtremedownloadmanager.com/";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "xtreme-download-manager";
  };
}
