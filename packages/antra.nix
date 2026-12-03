/*
  Antra (desktop music library builder: turns Spotify/YouTube Music/Apple
  Music/Amazon Music/Tidal/Qobuz/Deezer links into a tagged local FLAC/ALAC/
  AAC/MP3 library) from the official x86_64 AppImage.

  The AppImage is a squashfs containing a single Tauri binary linked against
  webkit2gtk-4.1, GTK3 and libsoup3. It is run unpatched inside an FHS env, like
  the other Tauri bundles here: the app shells out to ffmpeg/ffprobe and yt-dlp
  for downloads and post-processing, and provides them in the env.

  Keep `version`, the GitHub-release `url` and `hash` as plain strings so
  scripts/update.sh can auto-bump it (tags are `v<version>`, the asset name is
  unversioned).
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
  pname = "antra";
  version = "2.0.0";

  src = fetchurl {
    url = "https://github.com/anandprtp/Antra/releases/download/v${version}/Antra-Linux.AppImage";
    hash = "sha256-0Mgro92rmaFdOZ4sq58q8/SGUxPUAwIYDlpVoFnqSro=";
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
      mkdir -p $out
      cp -r source/usr $out/
      # 7z drops the squashfs mode bits, so restore the executable bit.
      chmod +x $out/usr/bin/Antra
      runHook postInstall
    '';
  };
in
buildFHSEnv {
  inherit pname version;

  targetPkgs =
    pkgs: with pkgs; [
      # what the binary links against
      gtk3
      webkitgtk_4_1
      libsoup_3
      glib
      cairo
      gdk-pixbuf
      pango
      dbus
      # TLS for libsoup (loaded as a GIO module, see GIO_EXTRA_MODULES below)
      glib-networking
      # input / rendering
      libX11
      libxkbcommon
      wayland
      libGL
      libglvnd
      mesa
      fontconfig
      freetype
      dejavu_fonts
      adwaita-icon-theme
      hicolor-icon-theme
      shared-mime-info
      cacert
      # Antra shells out to these for downloading and tagging.
      ffmpeg
      yt-dlp
      openssl
      zlib
      stdenv.cc.cc.lib
    ];

  runScript = writeShellScript "antra-run" ''
    export GIO_EXTRA_MODULES=/usr/lib/gio/modules
    export XDG_DATA_DIRS="${gtk3}/share/gsettings-schemas/${gtk3.name}:${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}:/usr/share:''${XDG_DATA_DIRS:-}"
    exec ${unwrapped}/usr/bin/Antra "$@"
  '';

  extraInstallCommands = ''
    mkdir -p $out/share/icons
    cp -r ${unwrapped}/usr/share/icons/hicolor $out/share/icons/

    mkdir -p $out/share/applications
    cat > $out/share/applications/antra.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=Antra
    Comment=Lossless music library downloader
    Exec=$out/bin/${pname} %U
    Icon=Antra
    Terminal=false
    Categories=AudioVideo;Audio;
    EOF
  '';

  passthru = { inherit unwrapped; };

  meta = {
    description = "Desktop music library builder for Spotify, YouTube Music, Tidal, Qobuz, Deezer and more";
    homepage = "https://github.com/anandprtp/Antra";
    license = lib.licenses.elastic20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
