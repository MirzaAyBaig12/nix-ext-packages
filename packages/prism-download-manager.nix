/*
  Prism Download Manager (Tauri/WebKitGTK, browser integration + video downloader)
  from the official .deb.

  The deb ships two binaries (/usr/bin/prism and /usr/bin/prism-native-host) plus
  the unpacked browser extension under /usr/lib/Prism/extension. They are run
  unpatched inside an FHS env: Tauri resolves its resources relative to the
  binary (${unwrapped}/usr/bin/../lib/Prism) and the native messaging manifest
  points at the native host next to it, so both need the original layout.
  Prism also shells out to tools it downloads itself (yt-dlp, ffmpeg); an FHS
  env lets those generic Linux binaries run too.

  For scripts/update.sh to auto-bump it, keep `version`, `url` and `hash` as plain
  strings and the url on the GitHub release pattern below (tags are `v<version>`).

  Prism has a self-updater; it can't replace anything in the read-only store, so
  update this package instead (Settings -> General -> Check for updates can be
  turned off in the app).
*/
{
  lib,
  stdenvNoCC,
  fetchurl,
  dpkg,
  buildFHSEnv,
  writeShellScript,
  writeTextDir,
  gtk3,
  gsettings-desktop-schemas,
}:

let
  pname = "prism-download-manager";
  version = "1.2.17";

  src = fetchurl {
    url = "https://github.com/FortoGraphy/prism-download-manager/releases/download/v${version}/Prism_${version}_amd64.deb";
    hash = "sha256-YcnVqkxw+nuHE3ZXqZCCbC6GXt6LaaVzwr9jxEiO8q0=";
  };

  # The deb's payload, untouched.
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
      cp -r usr $out/
      runHook postInstall
    '';
  };

  # Firefox/Zen native messaging manifest for the browser extension. Keep it out
  # of the package output: it only makes sense for browsers that have the Prism
  # extension forced on, so the browser module opts in with
  #   nativeMessagingHosts = [ pkgs.prism-download-manager.nativeMessagingHost ];
  # The layout (<root>/lib/mozilla/native-messaging-hosts/*.json) is what
  # nixpkgs' wrapFirefox symlinks from.
  nativeMessagingHost = writeTextDir "lib/mozilla/native-messaging-hosts/dev.prism.host.json" (
    builtins.toJSON {
      name = "dev.prism.host";
      description = "Prism Download Manager native messaging host";
      path = "${unwrapped}/usr/bin/prism-native-host";
      type = "stdio";
      allowed_extensions = [ "prism@prismdl.site" ];
    }
  );
in
buildFHSEnv {
  inherit pname version;

  targetPkgs =
    pkgs: with pkgs; [
      # what the binary links against (the deb's Depends: webkit2gtk-4.1, gtk-3,
      # libayatana-appindicator3-1, ffmpeg)
      gtk3
      webkitgtk_4_1
      libsoup_3
      glib
      cairo
      gdk-pixbuf
      pango
      dbus
      libayatana-appindicator
      ffmpeg
      # TLS for libsoup (loaded as a GIO module, see GIO_EXTRA_MODULES below)
      glib-networking
      # webview rendering, fonts, icons
      libGL
      libglvnd
      mesa
      libxkbcommon
      wayland
      fontconfig
      freetype
      dejavu_fonts
      adwaita-icon-theme
      hicolor-icon-theme
      shared-mime-info
      cacert
      # media/video downloads (Prism otherwise fetches its own copies)
      yt-dlp
      openssl
      zlib
      stdenv.cc.cc.lib
    ];

  runScript = writeShellScript "prism-run" ''
    # libsoup needs glib-networking's GIO modules for https
    export GIO_EXTRA_MODULES=/usr/lib/gio/modules
    # GTK file dialogs abort without the gtk3 / desktop gsettings schemas
    export XDG_DATA_DIRS="${gtk3}/share/gsettings-schemas/${gtk3.name}:${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}:/usr/share:''${XDG_DATA_DIRS:-}"
    # Keep the deb's layout: Tauri finds /usr/lib/Prism relative to this binary,
    # and browser integration registers the native host sitting next to it.
    exec ${unwrapped}/usr/bin/prism "$@"
  '';

  extraInstallCommands = ''
    mkdir -p $out/share/icons
    cp -r ${unwrapped}/usr/share/icons/hicolor $out/share/icons/

    # absolute Exec: some compositors (kwin) don't resolve a bare Exec via PATH.
    # buildFHSEnv names the launcher after pname, so there is no bin/prism.
    mkdir -p $out/share/applications
    cat > $out/share/applications/prism.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=Prism
    Comment=Fast multi-connection download manager
    Exec=$out/bin/${pname} %U
    Icon=prism
    Terminal=false
    Categories=Utility;Network;
    MimeType=application/x-bittorrent;x-scheme-handler/magnet;
    StartupWMClass=prism
    EOF
  '';

  passthru = { inherit unwrapped nativeMessagingHost; };

  meta = {
    description = "Fast multi-connection download manager with browser integration";
    homepage = "https://prismdl.site";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
