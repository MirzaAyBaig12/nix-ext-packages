/*
  Rusty Teams (native Microsoft Teams chat client, Rust/GPUI) from the
  official x86_64 .deb release.

  The deb ships a single dynamically linked binary (/usr/bin/teams) plus a
  desktop entry, icons and AppStream metadata. It is run unpatched inside an
  FHS env (no patchelf): the binary uses GNU DT_RELACOUNT packed-relative
  relocations which patchelf can corrupt, and the FHS env also gives it a
  normal /lib64 + /usr/lib layout for runtime dlopen (GL/Vulkan, portal
  helpers, etc.).

  For scripts/update.sh to auto-bump it, keep `version`, the GitHub-release
  `url` and `hash` as plain strings (tags are `v<version>`).
  `# updater: newest` tracks the highest version overall, so a newer nightly
  beats an older stable (but a stable beats a same-base prerelease).

  The upstream app can self-update; that can't replace anything in the
  read-only Nix store, so update this package instead.
*/
# updater: newest
{
  lib,
  stdenvNoCC,
  fetchurl,
  dpkg,
  buildFHSEnv,
  writeShellScript,
}:

let
  pname = "rusty-teams";
  version = "0.12.0-nightly.202612230854";

  src = fetchurl {
    url = "https://github.com/danieldaeschle/rusty-teams/releases/download/v${version}/rusty-teams-${version}-linux-x86_64.deb";
    hash = "sha256-nvUk82RQG4u59/kytKiZmmHbP5ZIO4vPp0R96Mhjywc=";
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
in
buildFHSEnv {
  inherit pname version;

  targetPkgs =
    pkgs: with pkgs; [
      # what the binary links against (see readelf -d)
      glib
      libgcc
      libpulseaudio
      alsa-lib
      libxcb
      fontconfig
      freetype
      libxkbcommon
      stdenv.cc.cc.lib
      # X11/Wayland + GL/Vulkan stack (dlopened by GPUI/renderer and the deb's recommends)
      libGL
      libglvnd
      mesa
      vulkan-loader
      libx11
      libxext
      libxfixes
      libxdamage
      libxrandr
      libxcomposite
      wayland
      libxkbcommon
      # media/call deps from the deb's recommends
      pipewire
      libva
      libdrm
      mesa # gbm lives here
      # misc runtime
      dbus
      openssl
      zlib
      cacert
      xdg-utils
    ];

  runScript = writeShellScript "rusty-teams-run" ''
    exec ${unwrapped}/usr/bin/teams "$@"
  '';

  extraInstallCommands = ''
    mkdir -p $out/share
    cp -r ${unwrapped}/usr/share/applications $out/share/
    cp -r ${unwrapped}/usr/share/icons $out/share/
    cp -r ${unwrapped}/usr/share/metainfo $out/share/
    cp -r ${unwrapped}/usr/share/doc $out/share/ 2>/dev/null || true

    # Keep upstream's desktop entry (Exec/Icon/StartupWMClass already match),
    # but make Exec absolute so compositors resolve it reliably.
    substituteInPlace $out/share/applications/rusty-teams.desktop \
      --replace-fail 'Exec=teams' 'Exec='"$out"'/bin/${pname}'

    # Upstream binary is named `teams`; keep that name available too.
    ln -s ${pname} $out/bin/teams
  '';

  passthru = { inherit unwrapped; };

  meta = {
    description = "Native Microsoft Teams chat client";
    homepage = "https://rusty-teams.app/";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
