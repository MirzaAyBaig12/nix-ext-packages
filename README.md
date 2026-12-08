# nix-ext-packages

Nix packaging for external apps that aren't in nixpkgs (AppImages, upstream `.deb`s,
prebuilt tarballs), plus a couple of NixOS / home-manager modules. Built for
`x86_64-linux`.

It also fills two public **[Cachix binary caches](#binary-cache)**, including one with **Lix built
from its `main` branch** (ahead of nixpkgs), so you can run a newer Lix without compiling it yourself.

A GitHub Action runs every 4 hours, bumps versions and hashes (`scripts/update.sh`,
`scripts/update-natsumi.sh`), checks the flake and builds every package before pushing.

## Usage

```nix
{
  inputs.nix-ext-packages = {
    url = "github:MirzaAyBaig12/nix-ext-packages";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

Then install a package, for example:

```nix
environment.systemPackages = [
  inputs.nix-ext-packages.packages.x86_64-linux.openidea
];
```

Or just try one: `nix run github:MirzaAyBaig12/nix-ext-packages#openidea`

### NixOS Discord Rich Presence

Add `nix-ext-packages.homeManagerModules.nix-rpc` to your Home Manager modules,
then enable the fallback with your Discord application's ID:

```nix
programs.nix-rpc = {
  enable = true;
  clientId = "YOUR_DISCORD_APPLICATION_ID";
  # Set this if /etc/machine-id was not created on the original install.
  # installationDate = "2024-04-15";
};
```

Create a Discord application named **NixOS** and upload any icon you want in
Discord's Developer Portal. The package leaves the activity image unset. It
uses `/etc/machine-id`'s modification date as the installation start by default;
`installationDate` can override it in ISO date or timestamp format. The Home
Manager service clears its activity and disconnects while another process has an
active Discord IPC connection, then reconnects when that client disconnects.

### Spotify → DAP

Now lives in its own repo: [music2dap](https://github.com/MirzaAyBaig12/music2dap).

## Binary cache

Two public [Cachix](https://cachix.org) caches, both filled by GitHub Actions in this repo:

| Cache | URL | Public key | What's in it |
| --- | --- | --- | --- |
| `lix` | `https://lix.cachix.org` | `lix.cachix.org-1:Pnz9vvW0pvlTmUAFmvlx3LHseovdCUMf81z69y6AYAw=` | [Lix](https://lix.systems) built from its **`main` branch** through the official [lix-module](https://git.lix.systems/lix-project/nixos-module), plus the other things its overlay builds (`nix-eval-jobs`, `nix-doc`) |
| `nix-ext-packages` | `https://nix-ext-packages.cachix.org` | `nix-ext-packages.cachix.org-1:Jg15MvXM0xKhn4pymDYoWfA7t5SdIGUVQeywOe9j9EU=` | `cpak`, `nil` (rebuilt against Lix) and the Dux suite |

**If you only want Lix, you only need the `lix` cache.** It exists so Lix can run ahead of nixpkgs
(nixpkgs' Lix lags `main` and the release branches) without a ~40 minute local compile after every
bump.

Lix `main` is a development branch (at the time of writing it is 2.97.0-dev) and moves about
daily, so expect the occasional breakage. This is a personal cache, best effort, and not
affiliated with the Lix project.

### Use the cache

```nix
nix.settings = {
  extra-substituters = [ "https://lix.cachix.org" ];
  extra-trusted-public-keys = [
    "lix.cachix.org-1:Pnz9vvW0pvlTmUAFmvlx3LHseovdCUMf81z69y6AYAw="
  ];
};
```

Nix only trusts a new cache after a build has activated it, so for the first switch pass it on
the command line (as root, or as a trusted user):

```sh
nixos-rebuild switch --flake . \
  --option extra-substituters https://lix.cachix.org \
  --option extra-trusted-public-keys "lix.cachix.org-1:Pnz9vvW0pvlTmUAFmvlx3LHseovdCUMf81z69y6AYAw="
```

### Run Lix from `main`

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Lix source, tracking main.
    lix = {
      url = "https://git.lix.systems/lix-project/lix/archive/refs/heads/main.tar.gz";
      flake = false;
    };

    # The module builds whatever `lix` points at (without the override it uses its own stale pin).
    lix-module = {
      url = "https://git.lix.systems/lix-project/nixos-module/archive/main.tar.gz";
      inputs.lix.follows = "lix";
    };
  };

  outputs = { nixpkgs, lix-module, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        lix-module.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

### What gets cached, and when

| What | Cache | Workflow |
| --- | --- | --- |
| `lix`, `nix-eval-jobs`, `nix-doc` (Lix `main` via lix-module's overlay) | `lix` | [`cache-lix`](.github/workflows/cache-lix.yml) |
| `cpak` ([Containerpak/cpak](https://github.com/Containerpak/cpak) `v2`), `nil` | `nix-ext-packages` | [`cache-misc`](.github/workflows/cache-misc.yml) |
| Dux suite: `dux-shell`, `quickshell`, `dux-greeter`, `dux-search`, `dux-gop`, `dux-files`, plugins ([duxlabs-dev](https://github.com/duxlabs-dev) `master` branches) | `nix-ext-packages` | [`cache-dux`](.github/workflows/cache-dux.yml) |

The workflows only do real work when upstream has new commits. Every 15 minutes a cheap check
(a few `git ls-remote` calls, no Nix) looks at the commits that feed the build: Lix `main`, plus
lix-module and nixpkgs `nixos-unstable`, because those change the derivation (and the store path)
even when Lix itself didn't move. If that exact set was already built the run ends within
seconds, otherwise it builds and pushes. The revisions each run used are in its job summary. A
failed build is retried at most every 6 hours (or when upstream changes), and you can force one
from the Actions tab. `nil` is only built once the matching Lix is in the `lix` cache, since its
tests run against Lix.

### Will it hit for me?

Store paths depend on the exact nixpkgs revision and Lix commit, and the caches are built against
the latest `nixos-unstable` and Lix `main`. So:

- Follow `nixos-unstable` and update shortly after a green run. If nixpkgs or Lix `main` moved in
  between, you compile once and the next run covers it.
- Your own overlays that change `stdenv` or Lix's dependencies will miss.
- Check before you switch (the path is whatever your config evaluates):

  ```sh
  nix path-info --store https://lix.cachix.org \
    "$(nix eval --raw .#nixosConfigurations.myhost.pkgs.lix.outPath)"
  ```

## Packages

| Package | Description | Packaged from |
| --- | --- | --- |
| [`antra`](packages/antra.nix) | Antra, a desktop music library builder that turns Spotify/YouTube Music/Apple Music/Amazon Music/Tidal/Qobuz/Deezer links into a tagged local FLAC/ALAC/AAC/MP3 library. Uses FFmpeg and yt-dlp from the FHS env. | Official AppImage, run in an FHS env |
| [`bibata-material-cursor`](packages/bibata-material-cursor.nix) | Bibata Material cursor themes (dark variants), a Material Design 3 take on Bibata. nixpkgs' `bibata-cursors` has no Material variants. | Prebuilt release tarball |
| [`browser-ext-sync`](packages/browser-ext-sync.nix) | Script that installs Chrome Web Store extensions declaratively for Helium and ungoogled-chromium, which can't install them on their own. Also pins, prunes and installs uBlock Origin (MV2). Used by the `browser-extensions` module. | Shell script (nothing fetched) |
| [`elixiroffice`](packages/elixiroffice.nix) | ElixirOffice, an open-source office suite with a Microsoft Office-style ribbon (desktop beta). Runs in an FHS env. | Official AppImage, run in an FHS env |
| [`flacora`](packages/flacora.nix) | Flacora, downloads tracks in true FLAC from Tidal, Qobuz, Amazon Music and Deezer. Needs FFmpeg and a downloader extension (fetched by the app on first use). | Official AppImage, run in an FHS env |
| [`hydra-launcher`](packages/hydra-launcher.nix) | Hydra, an open-source game launcher. | AppImage |
| [`hydra-rpc`](packages/hydra-rpc.nix) | Discord Rich Presence for Hydra/Wine/UMU games via arRPC. Detects games Hydra launches and reports them to an arRPC-capable client such as Yapfast. | Single-file Python script from upstream |
| [`nix-rpc`](packages/nix-rpc.nix) | NixOS Discord Rich Presence fallback, showing an installation age timer only while no other RPC client is connected. | Small Python IPC client |
| [`iloader`](packages/iloader.nix) | iloader, a user-friendly iOS sideloader (Tauri). Needs `services.usbmuxd.enable = true` for device access. | Official `.deb`, run in an FHS env |
| [`ladybird`](packages/ladybird.nix) | Ladybird, an independent web browser with its own engine. | Official Fedora RPM, run in an FHS env |
| [`lsm-installer`](packages/lsm-installer.nix) | Installer/launcher wrappers for Linux Subsystem for macOS (LSM). Runs upstream `install.sh` unmodified in an FHS env (no Nix rebuild of LSM); also provides `lsm`/`lsmd`/`lsm-manager` FHS wrappers for the binaries the installer places in `~/.local/bin`. | Upstream install script (pinned) in an FHS env |
| `reims-installer` | Installs the reims-vgpu runtime required by LSM (`reims-ctl` + custom QEMU + GPU libs). Runs upstream `packaging/linux/install-reims.sh` unmodified in the same FHS env. | Upstream reims install script (pinned) in an FHS env |
| [`mocktail`](packages/mocktail.nix) | Mocktail, an Android Roblox compatibility runtime for Linux. | Official `.deb`, patched with `autoPatchelfHook` |
| [`openidea`](packages/openidea.nix) | OpenIDEA, an open-source IDE inspired by IntelliJ IDEA, rebuilt in Rust (Tauri). Not affiliated with JetBrains, and JetBrains plugins don't work with it. | Official `.deb`, run in an FHS env |
| [`prism-download-manager`](packages/prism-download-manager.nix) | Prism, a fast multi-connection download manager with browser integration, video downloads and torrents. | Official `.deb`, run in an FHS env |
| [`sklauncher`](packages/sklauncher.nix) | SKLauncher, a Minecraft launcher. | AppImage |
| [`tauridium`](packages/tauridium.nix) | Tauridium, a lightweight Tauri-based web app hub compatible with Ferdium (uses native WebKitGTK instead of Electron). | Official `.deb`, patched with `autoPatchelfHook` |
| [`ventoy`](packages/ventoy.nix) | Ventoy, a tool to create bootable USB drives for ISO/WIM/IMG/VHD(x)/EFI files. Provides `ventoy` (CLI), `ventoy-web` (web UI) and `ventoy-gui` (GTK3 GUI). | Upstream release tarball, patched except the GTK3 binary |
| [`yapfast`](packages/yapfast.nix) | Yapfast, a native Discord/Matrix client that stays light on memory. Tracks upstream nightlies (GitHub prereleases), not the older stable release. | Official Arch `.pkg.tar.zst`, run in an FHS env |

## lsm-installer notes

`lsm-installer` runs the upstream installer unmodified inside an FHS env. It
installs LSM into `~/.local` (binaries in `~/.local/bin`, data/VMs in
`~/.local/share/lsm`) exactly like the upstream script.

- Run the installer: `lsm-installer` (or `lsm-installer --no-gui --yes`).
- LSM also needs the reims-vgpu runtime (`reims-ctl` + custom QEMU + GPU libs).
  Install it with `reims-installer` (same FHS env): `reims-installer --yes`.
  This runs upstream `packaging/linux/install-reims.sh` unmodified and installs
  into `~/.local/share/lsm` / `~/.cache/reims-ctl` (upstream defaults). Without
  it LSM fails with: `Linux runtime components are missing: reims-ctl is not installed`.
- After install, launch via the FHS wrappers this package provides: `lsm-manager`,
  `lsm`, `lsmd`. The upstream-built binaries in `~/.local/bin` are FHS-linked and
  won't start reliably on plain NixOS outside that env.
- The upstream installer also writes `~/.local/share/applications/lsm.desktop`
  with `Exec=LsmManager` / a `~/.local/bin` path. On NixOS, change that Exec to the
  absolute store path of `lsm-manager` (e.g. `$(readlink -f $(which lsm-manager))`)
  so your compositor (kwin/niri) can launch it; a wrapped desktop entry is also
  shipped by this package as `lsm-manager.desktop`.
- KVM (`/dev/kvm`, `kvm` group) and a working Vulkan GPU/ICD are required by LSM
  itself (the package can't grant these). `reims-installer` sets
  `REIMS_INSTALL_SKIP_HOST_CHECKS=1` by default so host-modifying steps
  (modprobe/usermod/udev/sysctl) are skipped inside the FHS env; configure those
  via NixOS.

## Modules

| Module | Description |
| --- | --- |
| `nixosModules.natsumi` / `homeManagerModules.natsumi` | `programs.natsumi`: installs fx-autoconfig and the [Natsumi](https://github.com/greeeen-dev/natsumi-browser) theme into a Firefox-family browser (Firefox, LibreWolf, Floorp). Sources are pinned as flake inputs and auto-bumped. |
| `homeManagerModules.browser-extensions` | `programs.ungoogled-chromium.extensions` and `programs.helium.extensions`: declarative Chrome Web Store extensions, built on `browser-ext-sync`. Doesn't install the browsers themselves. |
| `homeManagerModules.hydra-rpc` | `programs.hydra-rpc`: installs and configures `hydra-rpc` as a user service, plus a declarative `config.json` (blocklist, per-game overrides, extra settings). |
| `homeManagerModules.nix-rpc` | `programs.nix-rpc`: runs a Discord Rich Presence fallback in the graphical session, with a configurable application ID and installation date. |

There's also an overlay (`overlays.default`) that adds `pkgs.browser-ext-sync`
and `pkgs.ungoogled-chromium-base`.

## Adding a package

Copy [`template.nix`](template.nix) (AppImage template) to `packages/<name>.nix`, add it to
`flake.nix`, and run `./scripts/update.sh` to fill in the hash. Keep `version`, `url` and
`hash` as plain strings on a GitHub release URL so the auto-updater can bump it.

`ladybird` is the other kind of exception: its RPM is hosted in a yum repo at
`rpm.ladybird.org`, not on GitHub releases. `update.sh` reads that repo's `repodata` and bumps
`version`, the `-N.fcXX` release in the URL, and the hash automatically.

For a package whose upstream ships nightlies/betas as GitHub prereleases (like `yapfast`), add a
`# updater: prerelease` line: `update.sh` will then pick the newest prerelease from `/releases`
instead of `/releases/latest`, which only ever reports stable releases. If the asset name uses a
different version spelling, keep it in a `pkgver` string; the updater syncs it with `version` with
dashes removed (`0.5.0-nightly.X` -> `0.5.0nightly.X`).

## License

The packaging in this repo is mine; each package keeps its own upstream license
(see `meta.license` in the package files).
