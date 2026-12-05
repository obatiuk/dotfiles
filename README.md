# Dotfiles

[![Platform: Fedora](https://img.shields.io/badge/platform-Fedora-51A2DA.svg)](https://fedoraproject.org/)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

> [!NOTE]
> **Disclaimer:** This project was originally built by hand and now includes AI-generated updates, fixes, and
> improvements. Every change is supervised and tested by a human.

Personal `Fedora` workstation configuration driven by `GNU Make`. Starting from a minimal base install, it sets up
packages across `DNF5`, `Flatpak`, `Snap`, and `AppImage`, symlinks user configs into `$HOME`, renders `/etc` and
`systemd` templates, configures the `GNOME` desktop, applies hardware fixes, and schedules `Restic` backups.

Personal secrets, `NetworkManager` profiles, firewall zones, and backup endpoints (`include/secrets.mk`) are encrypted
with `git-crypt`, and user paths target this specific setup. Treat the repository as a reference or adapt `Makefile`,
`include/secrets.mk`, and `.gitattributes` before running it on your own machine.

## Fresh System Setup

### 1. Before You Start

1. **Install Fedora:** Install a supported release from the [Fedora Project](https://fedoraproject.org/). The minimal
   [Fedora Everything](https://alt.fedoraproject.org/en/everything/) image works best because the `Makefile` installs
   `gnome-desktop` and enables `GDM` directly without default desktop bloat.
2. **Restore Home Data:** Restore your personal files and `~/.password-store` (`pass`) backups into `$HOME`.
3. **Prepare Your `GPG` Keyring:** `git-crypt` requires your private `GPG` key before `make` can parse
   `include/secrets.mk`. Because `.bashrc.d/bashrc-xdg` relocates `GNUPGHOME` to `~/.local/share/gnupg`, restore or
   import your keys into `~/.local/share/gnupg` rather than `~/.gnupg` so they stay available after bootstrap.

### 2. Bootstrap

Run the setup as your regular user, never as `root` (`make` aborts when `UID` is `0` and calls `sudo` only where
needed):

```bash
# Install bootstrap prerequisites
sudo dnf install -y git git-crypt make gnupg2

# Use the XDG GPG keyring path configured by these dotfiles
export GNUPGHOME="${HOME}/.local/share/gnupg"
# gpg --import /path/to/private-key.asc

# Clone the repository and run the setup wrapper
mkdir -pv "${HOME}/.home"
git clone https://github.com/obatiuk/dotfiles.git "${HOME}/.home/.dotfiles.d"
bash "${HOME}/.home/.dotfiles.d/setup"
```

The `setup` script unlocks `git-crypt`, runs `make init --trace` (upgrading the OS, installing packages, linking
dotfiles, applying patches, and enabling `systemd` user backup timers), writes a full trace log to
`/tmp/dotfiles-init-*.log`, and asks whether to delete the log files afterward.

### 3. Post-Install Steps

A few interactive and credential tasks are intentionally left out of `make init`:

1. **Interactive Hardware & Security Setup:** Run `make -C ~/.home/.dotfiles.d setup` to configure `eCryptfs` private
   storage, `U2F` key permissions, Secure Boot `MOK` key enrollment (`mokutil` for signed `akmods` such as `NVIDIA`
   drivers), and `lm_sensors` hardware detection.
2. **Sync Backup Credentials to the Keyring:** Scheduled `Restic` user services read repository and `MQTT` secrets from
   `libsecret`. Once `~/.password-store` is restored, run `sync-restic-env-local --env-name=primary`,
   `sync-restic-env-local --env-name=secondary`, `sync-restic-env-cloud --env-name=cloud`, `sync-mqtt-env-primary`, and
   `sync-nebula-creds` from `~/.home/bin/`.
3. **Reboot:** Reboot to launch `GDM`/`GNOME`, apply kernel arguments, and complete `MOK Manager` key enrollment if
   prompted.

## Everyday Usage

| Target         | Alias    | What It Does                                                                               |
| :------------- | :------- | :----------------------------------------------------------------------------------------- |
| `make init`    | -        | Bootstrap a fresh host (`dnf` upgrade, batch `RPM`s, files, apps, patches, and timers).    |
| `make install` | -        | Install configured packages, extensions, desktop settings, and user services.              |
| `make files`   | -        | Symlink `$HOME` dotfiles and render `.template` configs into `$HOME` and `/etc`.           |
| `make patch`   | -        | Apply OS settings, `GNOME` tweaks, and auto-detected hardware patches.                     |
| `make setup`   | -        | Run interactive one-time setup tasks (`eCryptfs`, `U2F`, `MOK`, and `lm_sensors`).         |
| `make update`  | `update` | Update `DNF` packages, `Flatpak`s, `Snap`s, `AppImage`s, plugins, and `fwupd` firmware.    |
| `make check`   | -        | Audit OS `EOL`, security updates, `CPU`/firmware security, `SMART` disks, and `RPM` drift. |
| `make backup`  | `backup` | Run all `Restic` backup profiles and push `pass` password store changes.                   |
| `make clean`   | `clean`  | Clean `DNF` caches, orphaned/retired packages, unused runtimes, `Podman`, and journals.    |
| `make all`     | -        | Run `install`, `files`, `patch`, `update`, `clean`, `setup`, `check`, and `backup`.        |
| `make help`    | -        | List main `Makefile` targets (default goal when running bare `make`).                      |

- **Shell Shortcuts:** Interactive shells add `dotfiles` (`cd ~/.home/.dotfiles.d`), `update`, `backup`, and `clean`
  aliases, plus `search <pkg>` to query `DNF`, `Flatpak`, and `Snap` at once.
- **Granular Targets & Force Mode:** Individual packages, groups, checks, and backup pairs can run standalone (for
  example `make vscode`, `make gnome-settings`, `make check-security-updates`, or `make backup-home-primary`). Pass
  `-B` (`make -B files` or `make -B fonts`) to force re-linking or re-installation.

## How It Is Organized

```text
~/.home/.dotfiles.d/
├── Makefile              # Entrypoint rules for packages, files, patches, checks, updates, and backups
├── setup                 # Fresh-host bootstrap wrapper (git-crypt unlock + traced make init)
├── fsroot/
│   ├── etc/              # System configs and .template files installed into /etc
│   └── home/<user>/      # User configs symlinked into $HOME and custom tools in ~/.home/bin
└── include/
    ├── DE/GNOME/         # GNOME desktop packages, extensions, themes, and dconf .ini profiles
    ├── device/<model>/   # Auto-detected hardware quirks (for example xps-15-7590)
    └── secrets.mk        # git-crypt encrypted host variables
```

- **Symlinks & Templates:** Dotfiles under `fsroot/home/<user>/` symlink directly into `$HOME` with `XDG` base
  directories configured in `.bashrc.d/bashrc-xdg` to keep `$HOME` uncluttered. System files and `systemd` units ending
  in `.template` render via `envsubst` on install, while `sync-gnome-settings` writes live `dconf` tweaks back to
  tracked `.ini` files.
- **Auto-Detected Hardware Profiles:** `Makefile` reads `/sys/devices/virtual/dmi/id/product_name` (falling back to
  `hostnamectl`) and includes `include/device/<model>/<model>.mk` automatically when a matching profile exists (such as
  `xps-15-7590` for `Dell XPS 15 7590` audio/Bluetooth fixes, deep sleep, `NVIDIA` drivers, and
  `Dell Command | Configure` `BIOS` setup).
- **Metered-Aware `Restic` Backups:** `systemd` user timers run lock-guarded `restic-backup`, `restic-stats`, and
  `restic-check` jobs across `primary`, `secondary`, and `cloud` targets, reporting state and auto-discovery sensors to
  `Home Assistant` over `MQTT`. When internet verification is enabled, the backup agent checks
  [`netgear-lte2mqtt`](https://github.com/obatiuk/netgear-lte2mqtt) over `MQTT` and aborts if wired `WAN` has failed
  over to cellular `LTE`.
- **System Health & Custom `CLI` Tools:** `make check` verifies OS `EOL` dates, pending security advisories, `CPU`
  mitigations, `fwupd` security, `firewalld`, `SSH`, internal `Root CA` trust, `NVMe`/`SATA` `SMART` health,
  `rasdaemon` memory logs, disk space, and `RPM` config drift. Scripts in `~/.home/bin/` also handle `AppImage` desktop
  integration (`appimage`), `gdctl` and `DDC/CI` monitor switching (`switch-monitor`, `dell-kvm-switch-input`), and
  gaming session setup (`start-steam`).

## License

[MIT](LICENSE)
