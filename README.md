# nix-ext-packages

Nix packaging for external apps that aren't in nixpkgs (AppImages, upstream `.deb`s,
prebuilt tarballs), plus a couple of NixOS / home-manager modules. Built for
`x86_64-linux`.

It also fills a public **[Cachix binary cache](#binary-cache)**. For cached Lix `main`, see
[lix-source](https://github.com/MirzaAyBaig12/lix-source).

A GitHub Action runs every 4 hours, bumps versions and hashes (`scripts/update.sh`,
`scripts/update-natsumi.sh`), checks the flake and builds every package before pushing.

## Usage

```nix
{
  inputs.nix-ext-packages.url = "github:MirzaAyBaig12/nix-ext-packages";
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

`cpak` and `nil` (rebuilt against Lix) are pushed to a public [Cachix](https://cachix.org) cache by
the [`cache-misc`](.github/workflows/cache-misc.yml) workflow:

```nix
nix.settings = {
  extra-substituters = [ "https://nix-ext-packages.cachix.org" ];
  extra-trusted-public-keys = [
    "nix-ext-packages.cachix.org-1:Jg15MvXM0xKhn4pymDYoWfA7t5SdIGUVQeywOe9j9EU="
  ];
};
```

Lix `main` itself is built and cached by [lix-source](https://github.com/MirzaAyBaig12/lix-source).

## Packages

| Package | Description | Packaged from |
| --- | --- | --- |
| [`antra`](packages/antra.nix) | Antra, a desktop music library builder that turns Spotify/YouTube Music/Apple Music/Amazon Music/Tidal/Qobuz/Deezer links into a tagged local FLAC/ALAC/AAC/MP3 library. Uses FFmpeg and yt-dlp from the FHS env. | Official AppImage, run in an FHS env |
| [`bibata-material-cursor`](packages/bibata-material-cursor.nix) | Bibata Material cursor themes (dark variants), a Material Design 3 take on Bibata. nixpkgs' `bibata-cursors` has no Material variants. | Prebuilt release tarball |
| [`browser-ext-sync`](packages/browser-ext-sync.nix) | Script that installs Chrome Web Store extensions declaratively for Helium and ungoogled-chromium, which can't install them on their own. Also pins, prunes and installs uBlock Origin (MV2). Used by the `browser-extensions` module. | Shell script (nothing fetched) |
| [`flacora`](packages/flacora.nix) | Flacora, downloads tracks in true FLAC from Tidal, Qobuz, Amazon Music and Deezer. Needs FFmpeg and a downloader extension (fetched by the app on first use). | Official AppImage, run in an FHS env |
| [`free-download-manager`](packages/free-download-manager.nix) | Free Download Manager (FDM), a download accelerator and organizer with browser integration and torrent support. | Official `.deb`, patched with `autoPatchelfHook` |
| [`hydra-launcher`](packages/hydra-launcher.nix) | Hydra, an open-source game launcher. | AppImage |
| [`hydra-rpc`](packages/hydra-rpc.nix) | Discord Rich Presence for Hydra/Wine/UMU games via arRPC. Detects games Hydra launches and reports them to an arRPC-capable client such as Yapfast. | Single-file Python script from upstream |
| [`nix-rpc`](packages/nix-rpc.nix) | NixOS Discord Rich Presence fallback, showing an installation age timer only while no other RPC client is connected. | Small Python IPC client |
| [`iloader`](packages/iloader.nix) | iloader, a user-friendly iOS sideloader (Tauri). Needs `services.usbmuxd.enable = true` for device access. | Official `.deb`, run in an FHS env |
| [`ladybird`](packages/ladybird.nix) | Ladybird, an independent web browser with its own engine. | Official Fedora RPM, run in an FHS env |
| [`mocktail`](packages/mocktail.nix) | Mocktail, an Android Roblox compatibility runtime for Linux. | Official `.deb`, patched with `autoPatchelfHook` |
| [`openidea`](packages/openidea.nix) | OpenIDEA, an open-source IDE inspired by IntelliJ IDEA, rebuilt in Rust (Tauri). Not affiliated with JetBrains, and JetBrains plugins don't work with it. | Official `.deb`, run in an FHS env |
| [`sklauncher`](packages/sklauncher.nix) | SKLauncher, a Minecraft launcher. | AppImage |
| [`tauridium`](packages/tauridium.nix) | Tauridium, a lightweight Tauri-based web app hub compatible with Ferdium (uses native WebKitGTK instead of Electron). | Official `.deb`, patched with `autoPatchelfHook` |
| [`ventoy`](packages/ventoy.nix) | Ventoy, a tool to create bootable USB drives for ISO/WIM/IMG/VHD(x)/EFI files. Provides `ventoy` (CLI), `ventoy-web` (web UI) and `ventoy-gui` (GTK3 GUI). | Upstream release tarball, patched except the GTK3 binary |
| [`yapfast`](packages/yapfast.nix) | Yapfast, a native Discord/Matrix client that stays light on memory. Tracks upstream nightlies (GitHub prereleases), not the older stable release. | Official Arch `.pkg.tar.zst`, run in an FHS env |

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

`free-download-manager` has no GitHub releases and only a versionless `latest` `.deb` URL.
`update.sh` reads the SHA256 from FDM's download page, downloads the `.deb` only when that
changes, and takes the new `version` from the deb's control file.

For a package whose upstream ships nightlies/betas as GitHub prereleases (like `yapfast`), add a
`# updater: prerelease` line: `update.sh` will then pick the newest prerelease from `/releases`
instead of `/releases/latest`, which only ever reports stable releases. If the asset name uses a
different version spelling, keep it in a `pkgver` string; the updater syncs it with `version` with
dashes removed (`0.5.0-nightly.X` -> `0.5.0nightly.X`).

## License

The packaging in this repo is mine; each package keeps its own upstream license
(see `meta.license` in the package files).
