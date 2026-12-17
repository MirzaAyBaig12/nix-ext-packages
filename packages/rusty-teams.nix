/*
  Rusty Teams (native Microsoft Teams chat client, Rust/GPUI) from the
  official x86_64 .deb release.

  The deb ships a single dynamically linked binary (/usr/bin/teams) plus a
  desktop entry, icons and AppStream metadata. It links against common X11/
  Wayland/audio/font libraries and dlopens the GL/Vulkan stack at runtime, so
  the usual NixOS driver setup (/run/opengl-driver) is what provides the
  actual GPU driver.

  For scripts/update.sh to auto-bump it, keep `version`, the GitHub-release
  `url` and `hash` as plain strings (tags are `v<version>`).

  The upstream app can self-update; that can't replace anything in the
  read-only Nix store, so update this package instead.
*/
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  fontconfig,
  freetype,
  glib,
  libgcc,
  libpulseaudio,
  libxcb,
  libxkbcommon,
  libGL,
  vulkan-loader,
  wayland,
}:

let
  pname = "rusty-teams";
  version = "0.10.1";

  src = fetchurl {
    url = "https://github.com/danieldaeschle/rusty-teams/releases/download/v${version}/rusty-teams-${version}-linux-x86_64.deb";
    hash = "sha256-+E38//X/qC0GPZxKee+M4JdIfhKMdvYQD/kefMJdWO4=";
  };

  # Libraries the binary dlopens or that the deb recommends for
  # video/rendering/calls (the hard NEEDED deps are covered by buildInputs).
  runtimeLibs = lib.makeLibraryPath [
    libGL
    vulkan-loader
    wayland
  ];
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    alsa-lib
    fontconfig
    freetype
    glib
    libgcc.lib
    libpulseaudio
    libxcb
    libxkbcommon
    stdenv.cc.cc.lib
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin
    cp -a usr/bin/teams $out/bin/teams

    mkdir -p $out/share
    cp -a usr/share/applications $out/share/
    cp -a usr/share/icons $out/share/
    cp -a usr/share/metainfo $out/share/
    cp -a usr/share/doc $out/share/

    # The desktop entry already points at `teams` and uses the matching icon /
    # StartupWMClass; keep it as-is so AppStream metadata stays in sync.

    runHook postInstall
  '';

  postFixup = ''
    wrapProgram $out/bin/teams \
      --prefix LD_LIBRARY_PATH : "${runtimeLibs}"
  '';

  meta = {
    description = "Native Microsoft Teams chat client";
    homepage = "https://rusty-teams.app/";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "teams";
  };
}
