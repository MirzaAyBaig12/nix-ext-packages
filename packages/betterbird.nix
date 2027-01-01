# Betterbird from the official binaries (dropped from nixpkgs in PR #351205).
# adapted from github:bootlegsorcery/betterbird-nix
{
  lib,
  stdenv,
  fetchurl,
  wrapThunderbird,
  wrapGAppsHook3,
  autoPatchelfHook,
  patchelfUnstable,
  alsa-lib,
  gtk3,
}:

let
  version = "153.9.0esr-bb15";

  unwrapped = stdenv.mkDerivation {
    pname = "betterbird-unwrapped";
    inherit version;

    src = fetchurl {
      url = "https://www.betterbird.eu/downloads/LinuxArchive/betterbird-${version}.en-US.linux-x86_64.tar.xz";
      hash = "sha256-4ApGMELKvFsSlmlTkwKqX/ohtNEXBdNwnolZzXAPGW4=";
    };

    nativeBuildInputs = [
      wrapGAppsHook3
      autoPatchelfHook
      patchelfUnstable
    ];

    buildInputs = [ alsa-lib ];

    # Mozilla's relrhack processes relocations from a fixed offset.
    patchelfFlags = [ "--no-clobber-old-sections" ];

    # updates come from nix, not the app.
    postPatch = ''
      echo 'pref("app.update.auto", "false");' >> defaults/pref/channel-prefs.js
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p "$prefix/usr/lib/betterbird" "$out/bin"
      cp -r . "$prefix/usr/lib/betterbird"
      ln -s "$prefix/usr/lib/betterbird/betterbird" "$out/bin/betterbird"

      # wrapThunderbird expects the app under $out/lib.
      ln -s "$out/usr/lib" "$out/lib"
      gappsWrapperArgs+=(--argv0 "$out/bin/.betterbird-wrapped")

      runHook postInstall
    '';

    passthru = {
      applicationName = "Betterbird";
      binaryName = "betterbird";
      inherit gtk3;
      withFFmpeg = true;
      withGSSAPI = true;
    };

    meta = {
      description = "Fine-tuned version of Mozilla Thunderbird (official binary)";
      homepage = "https://www.betterbird.eu/";
      mainProgram = "betterbird";
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      license = lib.licenses.mpl20;
      platforms = [ "x86_64-linux" ];
    };
  };
in
wrapThunderbird unwrapped { libName = "betterbird"; }
