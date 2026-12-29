/*
  Mocktail (Android Roblox compatibility runtime) from the official x86_64
  .deb release. Unlike the .deb bundles in this repo (iloader, openidea), its
  binaries link against normal distro libraries rather than carrying their own
  libc/CEF, so autoPatchelfHook works and avoids an FHS env (Mocktail re-execs
  itself and helper binaries). The bundled Bionic/SDL shims in
  lib/x86_64-linux-gnu/mocktail/ are kept as shipped.

  The shipped libvulkan.so is linked against Ubuntu 26.04's libplacebo 7.360
  (libplacebo.so.360, including pl_log_create_360 and the 7.360 Vulkan feature
  ABI). nixpkgs ships 7.387 as libplacebo.so.387; aliasing that soname isn't
  enough (pl_log_create_387 and changed Vulkan structs crash the canary), so we
  build the exact 7.360.0 for this package and let autoPatchelf resolve the
  real SONAME.

  Mocktail's update canary requires a real libGLESv2 with all GL symbols; it
  only probes /usr/lib/... paths that do not exist on NixOS, so it falls back
  to its bundled Bionic GLES stub and refuses to install Roblox. The bin/mocktail
  wrapper exports MOCKTAIL_ANGLE_LIB_DIR and MOCKTAIL_GLES_LIBRARY pointing at
  libglvnd's GLES/EGL libraries, which Mocktail's re-execs (including the
  graphics canary) inherit.

  The binaries also want libyaml-0.so.2 (Ubuntu 26.04's 0.2.5 soname), while
  nixpkgs ships 0.2.6 as libyaml-0.so.1. We provide libyaml 0.2.5 for this
  package so autoPatchelf resolves the real SONAME instead of a risky shim.

  Keep `version`, the GitHub-release `url` and `hash` as plain strings so
  scripts/update.sh can bump them.
*/
{
  lib,
  stdenv,
  fetchurl,
  fetchFromGitLab,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  sdl3,
  sdl3-ttf,
  libplacebo,
  libglvnd,
  capstone,
  minizip,
  utf8proc,
  libsecret,
  webkitgtk_6_0,
  libadwaita,
  gtk4,
  libsoup_3,
  curl,
  openssl,
  zlib,
  libyaml,
  libpng,
  libelf,
  fontconfig,
  glib,
}:

let
  pname = "mocktail";
  version = "1.0.5";

  # Mocktail's binaries are linked against libyaml-0.so.2 (0.2.5). nixpkgs
  # ships 0.2.6 as libyaml-0.so.1, so autoPatchelf can't satisfy it; keep a
  # local 0.2.5 for this package instead of a soname shim.
  libyaml_0_2_5 = libyaml.overrideAttrs (old: rec {
    version = "0.2.5";
    src = fetchurl {
      url = "https://github.com/yaml/libyaml/archive/refs/tags/${version}.tar.gz";
      hash = "sha256-+iQNvyYr4FPziYAG1QLVFJNsgY5CKv3PM5IcY77Zvy4=";
    };
  });

  src = fetchurl {
    url = "https://github.com/komaruworld/mocktail/releases/download/${version}/mocktail_${version}_amd64.deb";
    hash = "sha256-PSJ9e5fUt791IRfXrbi6e9l9tHjMOuchW7iyyk5KskQ=";
  };

  # Mocktail's bundled libvulkan.so needs libplacebo 7.360's ABI (soname
  # libplacebo.so.360 and pl_log_create_360); nixpkgs has 7.387 instead.
  libplacebo_7_360 = libplacebo.overrideAttrs (old: rec {
    version = "7.360.0";
    src = fetchFromGitLab {
      domain = "code.videolan.org";
      owner = "videolan";
      repo = "libplacebo";
      tag = "v${version}";
      hash = "sha256-0d1coxOMDh5/Xi0dcI5rMgQVZojVE5j9Wt9LmsES3SM=";
    };
  });
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [ dpkg autoPatchelfHook makeWrapper ];

  buildInputs = [
    sdl3
    sdl3-ttf
    libplacebo_7_360
    capstone
    minizip
    utf8proc
    libsecret
    webkitgtk_6_0
    libadwaita
    gtk4
    libsoup_3
    curl
    openssl
    zlib
    libyaml_0_2_5
    libpng
    libelf
    fontconfig
    glib
    libglvnd
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -a usr/. $out/
    runHook postInstall
  '';

  postFixup = ''
    wrapProgram $out/bin/mocktail \
      --set-default MOCKTAIL_ANGLE_LIB_DIR "${libglvnd}/lib" \
      --set-default MOCKTAIL_GLES_LIBRARY "${libglvnd}/lib/libGLESv2.so.2"
  '';

  meta = {
    description = "Android Roblox compatibility runtime for Linux";
    homepage = "https://github.com/komaruworld/mocktail";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "mocktail";
  };
}
