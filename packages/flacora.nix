/*
  Flacora (download tracks in true FLAC from Tidal, Qobuz, Amazon Music,
  Deezer, ...) from the official x86_64 AppImage.

  The AppImage is a squashfs with a single self-contained binary at
  usr/bin/flacora. The binary only links against libc/libm/libgcc, so it is run
  unpatched in a minimal FHS env: ffmpeg and a Chromium-capable browser are
  downloaded by Flacora itself on first use into the user's data folder, and
  those generic Linux binaries need /lib64 plus a usable font/icon/cert set.

  Keep `version`, the GitHub-release `url` and `hash` as plain strings so
  scripts/update.sh can auto-bump it (tags are `v<version>`).
*/
{
  lib,
  stdenvNoCC,
  fetchurl,
  p7zip,
  buildFHSEnv,
  writeShellScript,
  gtk3,
  gsettings-desktop-schemas,
}:

let
  pname = "flacora";
  version = "1.0.4";

  src = fetchurl {
    url = "https://github.com/spotbye/Flacora/releases/download/v${version}/Flacora-${version}-linux-x64.AppImage";
    hash = "sha256-SDAQ5U+Zw6ocK20FC00O3b+Tp9VAaXc1z+glkL5hz9g=";
  };

  # Unpack the AppImage's squashfs without running its runtime.
  unwrapped = stdenvNoCC.mkDerivation {
    pname = "${pname}-unwrapped";
    inherit version src;

    nativeBuildInputs = [ p7zip ];

    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;

    unpackPhase = ''
      runHook preUnpack
      mkdir -p source
      7z x -osource $src
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out/usr/bin $out/share/icons/hicolor/1024x1024/apps
      # 7z drops the squashfs mode bits, so restore the executable bit.
      install -Dm755 source/usr/bin/flacora $out/usr/bin/flacora
      cp source/flacora.png $out/share/icons/hicolor/1024x1024/apps/flacora.png
      runHook postInstall
    '';
  };
in
buildFHSEnv {
  inherit pname version;

  targetPkgs =
    pkgs: with pkgs; [
      stdenv.cc.cc.lib
      # winit / iced load these lazily for Wayland and X11.
      wayland
      libxkbcommon
      xkeyboard-config
      libX11
      libxcb
      libXcursor
      libXi
      libXext
      libglvnd
      vulkan-loader
      # Flacora's "CloakBrowser" is a downloaded Chromium build, launched as a
      # child process inside this env; these are the usual Chromium runtime libs.
      glib
      gtk3
      gdk-pixbuf
      pango
      cairo
      atk
      at-spi2-atk
      at-spi2-core
      nss
      nspr
      alsa-lib
      cups
      dbus
      expat
      libdrm
      libgbm
      libxcomposite
      libxdamage
      libxrandr
      libxshmfence
      libxfixes
      libxtst
      libpulseaudio
      libkrb5
      libXScrnSaver
      systemd
      mesa
      zlib
      # Flacora downloads helpers, and uses ffmpeg for post-processing.
      ffmpeg
      xdg-utils
      # Trust, fonts and icons for the UI / downloaded helpers.
      cacert
      fontconfig
      dejavu_fonts
      hicolor-icon-theme
      adwaita-icon-theme
      shared-mime-info
    ];

  runScript = writeShellScript "flacora-run" ''
    # The loader from nixpkgs only searches its own store paths by default, so
    # Flacora's downloaded CloakBrowser (a plain FHS binary with no RPATH) can't
    # find the libs staged in /usr/lib64 unless we point it there explicitly.
    export LD_LIBRARY_PATH="/usr/lib64:/usr/lib:''${LD_LIBRARY_PATH:-}"
    export XDG_DATA_DIRS="${gtk3}/share/gsettings-schemas/${gtk3.name}:${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}:/usr/share:''${XDG_DATA_DIRS:-}"
    exec ${unwrapped}/usr/bin/flacora "$@"
  '';

  extraInstallCommands = ''
    mkdir -p $out/share/icons/hicolor/1024x1024/apps
    cp ${unwrapped}/share/icons/hicolor/1024x1024/apps/flacora.png $out/share/icons/hicolor/1024x1024/apps/

    mkdir -p $out/share/applications
    cat > $out/share/applications/flacora.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=Flacora
    Comment=Download tracks in true FLAC from Tidal, Qobuz, Amazon Music and Deezer
    Exec=$out/bin/${pname} %U
    Icon=flacora
    Terminal=false
    Categories=AudioVideo;Audio;
    EOF
  '';

  passthru = { inherit unwrapped; };

  meta = {
    description = "Download tracks in true FLAC from Tidal, Qobuz, Amazon Music and Deezer";
    homepage = "https://github.com/spotbye/Flacora";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
