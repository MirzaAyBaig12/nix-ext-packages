/*
  lsm-installer: runs the upstream Linux Subsystem for macOS install.sh
  (https://github.com/Long0823-1/Linux-Subsystem-for-macOS) unmodified inside
  an FHS env that satisfies its dependency checks.

  This does NOT rebuild the app the Nix way. The installer fetches/builds LSM
  into ~/.local (like on Arch/Ubuntu): it clones the source, builds with cmake,
  installs binaries to ~/.local/bin and data to ~/.local/share/lsm, and sets up
  the reims-vgpu runtime. VM data lives in ~/.local/share/lsm.

  Why FHS: the upstream installer and the binaries it produces expect FHS paths
  (/usr/include/qt6, /usr/lib, /lib64/ld-linux-x86-64.so.2). The built
  LsmManager/lsm/lsmd link against Qt6/WebEngine and other libs by soname, so
  they only run reliably inside the same FHS env on NixOS.

  This package also ships FHS wrappers (lsm, lsmd, lsm-manager) that exec the
  ~/.local/bin binaries installed by the script, so the installed app can be
  launched on NixOS without manually entering an FHS shell.

  NOTE: the installer writes a desktop entry pointing at ~/.local/bin/LsmManager
  (an absolute path). That binary is FHS-linked and will not start on plain
  NixOS outside this env. Use `lsm-manager` (this package) or edit the desktop
  entry Exec to the absolute store path of lsm-manager. See README.
*/
{
  lib,
  buildFHSEnv,
  fetchFromGitHub,
  writeShellScript,
  makeDesktopItem,
  symlinkJoin,
  runtimeShell,
  cacert,
  qt6,
}:

let
  pname = "lsm-installer";
  version = "0-unstable-2026-12-08";

  src = fetchFromGitHub {
    owner = "Long0823-1";
    repo = "Linux-Subsystem-for-macOS";
    rev = "df99d7ad557d5067c04953f3e720d565d385f1af";
    hash = "sha256-U6OX2CRnaGG0GacSrN9bkyTa4mzGT0FgwLqkfyrHFr0=";
  };

  # The upstream scripts, unmodified (pinned to the same rev as src).
  installScript = "${src}/install.sh";
  installReimsScript = "${src}/packaging/linux/install-reims.sh";

  # Shared target packages: everything install.sh checks for, plus what
  # build-user.sh / the built binaries need at build and run time.
  lsmTargetPkgs =
    pkgs:
    (with pkgs; [
      # --- tools install.sh checks for (missing_deps) ---
      git
      curl
      cacert
      gcc
      gnumake
      cmake
      ninja
      pkg-config
      gnutar
      openssh # ssh, scp, ssh-keygen
      qemu # qemu-img (and useful for runtime)
      mtools # mcopy
      libarchive # bsdtar
      xorriso
      unzip

      # --- build deps for packaging/linux/install-reims.sh (reims-vgpu runtime) ---
      # install-reims.sh clones steelbrain/reims-vgpu and runs its
      # scripts/install-ctl.sh which builds reims-ctl (Rust/cargo) and a custom
      # QEMU. These cover the packages it expects on Arch/Ubuntu.
      rustc
      cargo
      rustup
      clang
      llvmPackages.lld
      llvmPackages.libclang.lib
      rustPlatform.bindgenHook
      python3
      python3Packages.sphinx
      python3Packages.sphinx-rtd-theme
      meson
      flex
      bison
      glib.dev
      pixman
      SDL2
      SDL2_image
      gtk3.dev
      libepoxy.dev
      virglrenderer
      mesa
      libaio
      libcap_ng
      libseccomp
      libslirp.dev
      cyrus_sasl.dev
      rdma-core
      numactl
      libiscsi
      liburing
      libssh
      curl.dev
      libusb1.dev
      libpulseaudio
      pipewire.dev
      alsa-lib.dev
      libjack2
      gtk3
      libepoxy
      libslirp
      libpng
      libjpeg
      libtasn1
      snappy
      lzo
      keyutils
      libgbm
      libdrm.dev
      vulkan-headers
      spice-protocol
      dtc
      socat
      libffi.dev
      pcre2.dev

      # Qt6 (dev outputs provide headers and pkg-config .pc files that
      # install.sh and cmake look for). Declarative/webchannel/positioning/
      # websockets are required for Qt6WebEngineWidgets pkg-config to resolve.
      qt6.qtbase
      qt6.qtbase.dev
      qt6.qtwebengine
      qt6.qtwebengine.dev
      qt6.qtdeclarative
      qt6.qtdeclarative.dev
      qt6.qtwebchannel
      qt6.qtwebchannel.dev
      qt6.qtpositioning
      qt6.qtpositioning.dev
      qt6.qtwebsockets
      qt6.qtwebsockets.dev
      qt6.qttools
      qt6.qttools.dev
      qt6.qtwayland

      # --- libs from dep_install_command() / runtime ---
      spice
      libslirp
      libcacard
      vulkan-loader
      vulkan-headers
      libGL
      libglvnd
      libglvnd.dev # GL/gl.h, EGL/GLX headers + .pc files: CMake FindOpenGL needs OPENGL_INCLUDE_DIR
      libGLU
      libGLU.dev
      mesa
      libdrm
      libdrm.dev
      xorg.libX11
      xorg.libX11.dev
      xorg.xorgproto
      xorg.libxcb.dev
      libxkbcommon.dev # Qt6Gui's CMake config wants XKB
      fontconfig.dev
      freetype.dev
      wayland.dev
      dbus.dev
      glib.dev
      nspr.dev
      nss.dev
      alsa-lib.dev
      expat.dev
      zlib.dev
      xorg.libXrandr
      xorg.libXext
      xorg.libXrender
      xorg.libXi
      xorg.libXcursor
      xorg.libXfixes
      xorg.libxcb
      xorg.libxkbfile
      xorg.xcbutil
      xorg.xcbutilwm
      xorg.xcbutilimage
      xorg.xcbutilkeysyms
      xorg.xcbutilrenderutil
      libxkbcommon
      wayland
      fontconfig
      freetype
      dbus
      glib
      glib-networking
      nspr
      nss
      expat
      alsa-lib
      pipewire
      pulseaudio
      libcap
      systemd # libudev
      zlib
      openssl
      stdenv.cc.cc.lib

      # dialog + desktop helpers used by the installer / app
      zenity
      kdePackages.kdialog
      xdg-utils
      which
      procps
      coreutils
      findutils
      gnugrep
      gnused
      gawk
      file
      psmisc
      util-linux
      bash
    ]);

  commonProfile = ''
    export SSL_CERT_FILE=${cacert}/etc/ssl/certs/ca-bundle.crt
    export NIX_SSL_CERT_FILE=${cacert}/etc/ssl/certs/ca-bundle.crt
    # Make Qt platform plugins and pkg-config files discoverable inside the FHS.
    export QT_PLUGIN_PATH=/usr/lib/qt-6/plugins''${QT_PLUGIN_PATH:+:}''${QT_PLUGIN_PATH:-}
    export QML2_IMPORT_PATH=/usr/lib/qt-6/qml''${QML2_IMPORT_PATH:+:}''${QML2_IMPORT_PATH:-}
    export PKG_CONFIG_PATH=/usr/lib64/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig''${PKG_CONFIG_PATH:+:}''${PKG_CONFIG_PATH:-}
  '';

  # buildFHSEnv only links bin/include/lib/lib64/libexec/sbin/share into /usr,
  # but Qt6's CMake targets list ${prefix}/mkspecs/linux-g++ as an include dir
  # (it must exist or CMake's generate step fails). Merge qtbase's mkspecs
  # (out + dev) into /usr/mkspecs.
  lsmExtraBuildCommands = ''
    mkdir -p $out/usr/mkspecs
    for d in ${qt6.qtbase.dev}/mkspecs ${qt6.qtbase}/mkspecs; do
      cp -rsn "$d"/. $out/usr/mkspecs/
    done
  '';

  # FHS env that runs the upstream installer unmodified.
  installerFhs = buildFHSEnv {
    name = "lsm-installer";
    inherit pname version;

    targetPkgs = lsmTargetPkgs;
    extraBuildCommands = lsmExtraBuildCommands;
    profile = commonProfile;

    # HOME/XDG_RUNTIME_DIR/DISPLAY/WAYLAND_DISPLAY are passed through by
    # buildFHSEnv by default, so the Qt dialog works on Wayland and the install
    # lands in the real $HOME.
    runScript = writeShellScript "lsm-installer-run" ''
      exec ${runtimeShell} ${installScript} "$@"
    '';

    meta = {
      description = "Installer for Linux Subsystem for macOS (runs upstream install.sh in an FHS env)";
      homepage = "https://github.com/Long0823-1/Linux-Subsystem-for-macOS";
      license = lib.licenses.asl20;
      platforms = [ "x86_64-linux" ];
      mainProgram = "lsm-installer";
    };
  };

  # Installs the reims-vgpu runtime (reims-ctl + custom QEMU + GPU libs) that
  # LSM needs to boot macOS. This is the upstream packaging/linux/install-reims.sh
  # run unmodified in the same FHS env. It clones/builds steelbrain/reims-vgpu
  # under $HOME/reims-vgpu (or $LSM_REIMS_SRC) and installs into $LSM_ROOT.
  installReimsFhs = buildFHSEnv {
    name = "reims-installer";
    inherit version;
    pname = "reims-installer";
    targetPkgs = lsmTargetPkgs;
    extraBuildCommands = lsmExtraBuildCommands;
    profile = commonProfile;
    runScript = writeShellScript "reims-installer-run" ''
      # Skip host-modifying checks (modprobe/usermod/udev/sysctl) which can't be
      # done from inside the FHS env on NixOS; the user manages these via NixOS.
      export REIMS_INSTALL_SKIP_HOST_CHECKS="''${REIMS_INSTALL_SKIP_HOST_CHECKS:-1}"

      # Upstream install-ctl.sh detects distro package managers and may try to
      # sudo-apt/dnf/pacman install "missing" deps. Inside this FHS env the deps
      # are already provided by Nix, but dpkg/rpm/pacman are not the system of
      # record, so provide query shims that report packages present. This does not
      # modify the upstream scripts; it only adapts the environment.
      shimdir="$(mktemp -d "''${TMPDIR:-/tmp}/reims-shims.XXXXXX")"
      cat > "$shimdir/dpkg-query" <<'SH'
#!/bin/sh
# Pretend queried packages are installed so upstream doesn't try apt-get.
exit 0
SH
      cat > "$shimdir/rpm" <<'SH'
#!/bin/sh
# Pretend queried packages are installed so upstream doesn't try dnf.
exit 0
SH
      cat > "$shimdir/pacman" <<'SH'
#!/bin/sh
# Pretend queried packages are installed so upstream doesn't try pacman.
# pacman -Qq/-Qqg are used as presence checks; return success.
exit 0
SH
      cat > "$shimdir/sudo" <<'SH'
#!/bin/sh
# No privileged host mutations inside the FHS env; run the command directly.
exec "$@"
SH
      chmod +x "$shimdir/dpkg-query" "$shimdir/rpm" "$shimdir/pacman" "$shimdir/sudo"
      export PATH="$shimdir:$PATH"

      exec ${runtimeShell} ${installReimsScript} "$@"
    '';
    meta = {
      description = "Install reims-vgpu runtime required by Linux Subsystem for macOS";
      homepage = "https://github.com/Long0823-1/Linux-Subsystem-for-macOS";
      license = lib.licenses.asl20;
      platforms = [ "x86_64-linux" ];
      mainProgram = "reims-installer";
    };
  };

  # FHS wrapper to run a binary installed by the script into ~/.local/bin.
  mkLocalBinWrapper = name: localBin: buildFHSEnv {
    name = name;
    inherit version;
    pname = name;
    targetPkgs = lsmTargetPkgs;
    extraBuildCommands = lsmExtraBuildCommands;
    profile = commonProfile;
    runScript = writeShellScript "${name}-run" ''
      target="$HOME/.local/bin/${localBin}"
      if [ ! -x "$target" ]; then
        echo "${name}: $target not found. Run lsm-installer first." >&2
        exit 127
      fi
      exec "$target" "$@"
    '';
    meta = {
      description = "FHS wrapper for ~/.local/bin/${localBin} (installed by lsm-installer)";
      homepage = "https://github.com/Long0823-1/Linux-Subsystem-for-macOS";
      license = lib.licenses.asl20;
      platforms = [ "x86_64-linux" ];
      mainProgram = name;
    };
  };

  lsm = mkLocalBinWrapper "lsm" "lsm";
  lsmd = mkLocalBinWrapper "lsmd" "lsmd";
  lsmManager = mkLocalBinWrapper "lsm-manager" "LsmManager";

  desktopItem = makeDesktopItem {
    name = "lsm-manager";
    desktopName = "Linux Subsystem for macOS";
    comment = "Like WSL — but for macOS apps";
    exec = "${lsmManager}/bin/lsm-manager";
    icon = "lsm";
    terminal = false;
    categories = [ "Utility" ];
    startupWMClass = "LsmManager";
  };
in
symlinkJoin {
  name = "${pname}-${version}";
  inherit pname version;
  paths = [ installerFhs installReimsFhs lsm lsmd lsmManager ];

  postBuild = ''
    mkdir -p $out/share/applications
    cp ${desktopItem}/share/applications/*.desktop $out/share/applications/
    # Icon from the upstream source (used by the manager UI).
    if [ -f ${src}/src/lsm-manager/lsm.png ]; then
      mkdir -p $out/share/icons/hicolor/256x256/apps
      cp ${src}/src/lsm-manager/lsm.png $out/share/icons/hicolor/256x256/apps/lsm.png
    fi
  '';

  passthru = {
    inherit src installerFhs installReimsFhs lsm lsmd lsmManager;
    targetPkgs = lsmTargetPkgs;
    extraBuildCommands = lsmExtraBuildCommands;
  };

  meta = {
    description = "Installer + FHS launch wrappers for Linux Subsystem for macOS";
    homepage = "https://github.com/Long0823-1/Linux-Subsystem-for-macOS";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "lsm-installer";
  };
}
