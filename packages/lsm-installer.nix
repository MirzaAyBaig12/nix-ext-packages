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
  version = "0-unstable-2026-12-09";

  src = fetchFromGitHub {
    owner = "Long0823-1";
    repo = "Linux-Subsystem-for-macOS";
    rev = "39e8e02bde1631c42fc288dc445c31d40567e38f";
    hash = "sha256-xyAgY977r+JMfMf6erjTRzqkRn0XcRNtAa5v6sZLpvU=";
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
      libx11
      libx11.dev
      xorgproto
      libxcb.dev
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
      libxrandr
      libxext
      libxrender
      libxi
      libxcursor
      libxfixes
      libxcb
      libxkbfile
      libxcb-util
      libxcb-wm
      libxcb-image
      libxcb-keysyms
      libxcb-render-util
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

  # Extra deps only needed to BUILD the reims-vgpu runtime (reims-ctl + custom
  # QEMU + GPU libs) via packaging/linux/install-reims.sh. Kept separate so the
  # normal lsm-installer closure stays small.
  reimsTargetPkgs =
    pkgs:
    (lsmTargetPkgs pkgs)
    ++ (with pkgs; [
      # Rust toolchain for building reims-ctl / reims-vgpu components.
      rustc
      cargo
      rustup
      clang
      llvmPackages.lld
      llvmPackages.libclang.lib

      # QEMU / reims build deps (covers common Arch/Ubuntu build deps).
      python3
      python3Packages.sphinx
      python3Packages.sphinx-rtd-theme
      meson
      flex
      bison
      dtc
      socat
      spice-protocol
      spice
      pixman
      gnutls.dev
      harfbuzz.dev
      pango.dev
      cairo.dev
      gdk-pixbuf.dev
      atk.dev
      gtk3
      gtk3.dev
      libepoxy.dev
      virglrenderer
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
      SDL2
      SDL2_image
      libpng
      libjpeg
      libtasn1
      snappy
      lzo
      keyutils
      libgbm
      libffi.dev
      pcre2.dev

      # SDL3 (built by reims-vgpu) needs X11/Wayland dev + libudev/dbus systemd.
      systemd.dev
      libdecor
      wayland-protocols
      libxkbcommon
      libxkbcommon.dev
      libxrandr.dev
      libxext.dev
      libxrender.dev
      libxi.dev
      libxcursor.dev
      libxfixes.dev
      libxscrnsaver
      libxtst
      libxdmcp.dev
      libxinerama
      libxinerama.dev
      libdrm.dev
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
    targetPkgs = reimsTargetPkgs;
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
      cat > "$shimdir/rustup" <<'SH'
#!/bin/sh
# Nix provides rustc/cargo. Pretend rustup toolchain management succeeded.
case "$1" in
  toolchain) exit 0 ;;
  default) exit 0 ;;
  which)
    if [ -n "$2" ]; then command -v "$2" 2>/dev/null; else exit 0; fi
    ;;
  *) exit 0 ;;
esac
SH
      chmod +x "$shimdir/dpkg-query" "$shimdir/rpm" "$shimdir/pacman" "$shimdir/sudo" "$shimdir/rustup"

      # Prefer real Nix cargo/rustc over rustup proxy binaries (rustup proxies
      # fail when no default toolchain is configured).
      real_cargo=""
      real_rustc=""
      IFS=':' read -r -a _pdirs <<< "''${PATH:-}"
      for b in cargo rustc; do
        for d in "''${_pdirs[@]}"; do
          [ -n "$d" ] || continue
          p="$d/$b"
          [ -x "$p" ] || continue
          # Skip rustup proxies.
          if "$p" --version 2>&1 | grep -qi rustup; then
            continue
          fi
          if "$p" --version >/dev/null 2>&1; then
            if [ "$b" = "cargo" ]; then real_cargo="$p"; else real_rustc="$p"; fi
            break
          fi
        done
      done
      # Fallback: common Nix/FHS locations.
      if [ -z "$real_cargo" ]; then
        for p in /usr/bin/cargo /bin/cargo; do
          if [ -x "$p" ] && "$p" --version >/dev/null 2>&1 && ! "$p" --version 2>&1 | grep -qi rustup; then
            real_cargo="$p"; break
          fi
        done
      fi
      if [ -z "$real_rustc" ]; then
        for p in /usr/bin/rustc /bin/rustc; do
          if [ -x "$p" ] && "$p" --version >/dev/null 2>&1 && ! "$p" --version 2>&1 | grep -qi rustup; then
            real_rustc="$p"; break
          fi
        done
      fi
      if [ -n "$real_cargo" ]; then ln -sf "$real_cargo" "$shimdir/cargo"; fi
      # Wrap rustc to strip unstable `-Z` flags (e.g. -Zthreads=0 from
      # reims-vgpu .cargo/config.toml) which stable Nix rustc rejects.
      # Resolve a real (non-rustup-proxy) rustc at runtime to avoid rustup
      # proxies that successfully proxy a stable toolchain.
      cat > "$shimdir/rustc" <<'RUSTCWRAP'
#!/usr/bin/env bash
set -euo pipefail
args=()
skip_next=0
for a in "$@"; do
  if [ "$skip_next" = "1" ]; then skip_next=0; continue; fi
  case "$a" in
    -Z) skip_next=1; continue ;;
    -Z*) continue ;;
    *) args+=("$a") ;;
  esac
done
self="$(readlink -f "$0" 2>/dev/null || echo "$0")"
IFS=':' read -r -a _dirs <<< "''${PATH:-}"
for d in "''${_dirs[@]}" /usr/bin /bin; do
  [ -n "$d" ] || continue
  p="$d/rustc"
  [ -x "$p" ] || continue
  rp="$(readlink -f "$p" 2>/dev/null || echo "$p")"
  [ "$rp" = "$self" ] && continue
  case "$(basename "$rp")" in rustup|rustup-init|multirust) continue ;; esac
  skip=0
  for rup in "$d/rustup" /usr/bin/rustup /bin/rustup; do
    [ -x "$rup" ] || continue
    rrp="$(readlink -f "$rup" 2>/dev/null || echo "$rup")"
    [ "$rp" = "$rrp" ] && skip=1 && break
  done
  [ "$skip" = "1" ] && continue
  if "$p" --version 2>&1 | grep -qi rustup; then continue; fi
  exec "$p" "''${args[@]}"
done
echo "reims-installer: could not find a real (non-rustup) rustc in PATH" >&2
exit 1
RUSTCWRAP
      chmod +x "$shimdir/rustc"
      export RUSTC="$shimdir/rustc"
      if [ -x "$shimdir/cargo" ]; then export CARGO="$shimdir/cargo"; fi
      if [ -x "$shimdir/rustc" ]; then export RUSTC="$shimdir/rustc"; fi

      # Upstream install-ctl.sh prepends $CARGO_BIN ($CARGO_HOME/bin) to PATH when
      # it finds rustup there. The user's real ~/.cargo/bin often contains rustup
      # proxies, which would shadow Nix cargo/rustc and break the build. Use a
      # controlled CARGO_HOME that has real Nix tool symlinks but no rustup, while
      # preserving the user's cargo registry/git caches.
      real_cargo_home="''${CARGO_HOME:-$HOME/.cargo}"
      export CARGO_HOME="$shimdir/cargo-home"
      mkdir -p "$CARGO_HOME/bin"
      if [ -n "$real_cargo" ]; then ln -sf "$real_cargo" "$CARGO_HOME/bin/cargo"; fi
      if [ -x "$shimdir/rustc" ]; then ln -sf "$shimdir/rustc" "$CARGO_HOME/bin/rustc"; fi
      for item in registry git advisory-dbs .crates.toml .crates2.json .package-cache .package-cache-mutate; do
        if [ -e "$real_cargo_home/$item" ] && [ ! -e "$CARGO_HOME/$item" ]; then
          ln -s "$real_cargo_home/$item" "$CARGO_HOME/$item"
        fi
      done
      # Keep rustup metadata visible if present (harmless) but do NOT expose rustup proxy.
      export RUSTUP_HOME="''${RUSTUP_HOME:-$HOME/.rustup}"

      export PATH="$shimdir:$PATH"
      # Prevent rustup proxies (if any leak through) from complaining.
      export RUSTUP_TOOLCHAIN="''${RUSTUP_TOOLCHAIN:-stable}"

      # NixOS/FHS: staged QEMU may fail to load store libs during install-ctl.sh's
      # post-build device check even though reims-graphics-pci is compiled in.
      # Patch the local checkout's install-ctl.sh (idempotent) before running it.
      _reims_src="''${LSM_REIMS_SRC:-$HOME/reims-vgpu}"
      if [ -f "$_reims_src/scripts/install-ctl.sh" ] && grep -q 'has no reims-graphics-pci: was it configured with reims-vgpu' "$_reims_src/scripts/install-ctl.sh" 2>/dev/null; then
        python3 - "$_reims_src/scripts/install-ctl.sh" <<'PY2'
import pathlib,sys
p=pathlib.Path(sys.argv[1]); s=p.read_text()
old = '''    "$STAGE$PREFIX/bin/$bin" -device help 2>/dev/null | grep -q '"reims-graphics-pci"' || die "QEMU's $bin has no reims-graphics-pci: was it configured with reims-vgpu?"'''
if old in s:
    new = '''    if ! "$STAGE$PREFIX/bin/$bin" -device help 2>/dev/null | grep -q '"reims-graphics-pci"'; then
      # NixOS/FHS: staged binary may need explicit LD_LIBRARY_PATH to resolve store libs during this check.
      local _q_ldp=""
      for _p in /usr/lib /usr/lib64 /lib /lib64 /run/opengl-driver/lib; do [[ -d $_p ]] && _q_ldp="$_q_ldp''${_q_ldp:+:}$_p"; done
      if ! LD_LIBRARY_PATH="''${_q_ldp}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$STAGE$PREFIX/bin/$bin" -device help 2>/dev/null | grep -q '"reims-graphics-pci"'; then
        # Fallback: binary may be unloadable in this environment but still contain the device.
        if ! grep -aq 'reims-graphics-pci' "$STAGE$PREFIX/bin/$bin" 2>/dev/null; then
          die "QEMU's $bin has no reims-graphics-pci: was it configured with reims-vgpu?"
        fi
      fi
    fi'''
    p.write_text(s.replace(old,new))
    print('patched install-ctl.sh for NixOS/FHS QEMU device check')
PY2
      fi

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
