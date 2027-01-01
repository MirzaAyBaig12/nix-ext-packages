/*
  thunderbird-tray: the native-messaging tray host for the "Tray for
  Thunderbird" add-on. It keeps Thunderbird running in the system tray on Linux
  (hide on close, unread badge, menu actions) and is started by Thunderbird via
  native messaging.

  The add-on (.xpi) is installed separately in Thunderbird; this package only
  provides the tray program and its `thunderbird-tray install` helper which
  writes the native-messaging manifest into ~/.mozilla/native-messaging-hosts.

  The source tarball contains both the add-on and the host; we build the Python
  host from the `host/` subdirectory.

  To update, bump `version` and the source `hash` (the URL follows the tag).
*/
{
  lib,
  python3Packages,
  fetchurl,
  qt6,
}:

python3Packages.buildPythonApplication rec {
  pname = "thunderbird-tray";
  version = "0.2.1";
  pyproject = true;

  src = fetchurl {
    url = "https://github.com/kemalasliyuksek/thunderbird-tray/archive/refs/tags/v${version}.tar.gz";
    hash = "sha256-jh3MEllull6ca6WUhi6CowlwfyND+mXiE/1RV7LPPuI=";
  };

  sourceRoot = "thunderbird-tray-${version}/host";

  postPatch = ''
    substituteInPlace pyproject.toml \
      --replace-fail "uv_build>=0.13.5,<0.14.0" "uv_build>=0.13.4,<0.14.0"
  '';

  build-system = [ python3Packages.uv-build ];

  dependencies = [ python3Packages.pyqt6 ];

  nativeBuildInputs = [ qt6.wrapQtAppsHook ];

  buildInputs = [ qt6.qtbase ];

  # No graphical display in the sandbox; the tests are pure unit tests.
  nativeCheckInputs = [ python3Packages.pytestCheckHook ];

  preFixup = ''
    makeWrapperArgs+=("''${qtWrapperArgs[@]}")
  '';

  meta = {
    description = "System tray icon for Thunderbird on Linux (native messaging host)";
    homepage = "https://github.com/kemalasliyuksek/thunderbird-tray";
    changelog = "https://github.com/kemalasliyuksek/thunderbird-tray/releases/tag/v${version}";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "thunderbird-tray";
  };
}
