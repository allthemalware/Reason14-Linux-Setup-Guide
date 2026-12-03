# Reason 14 VST3 on Linux

Setup files, launcher scripts, and bundled [ReasonableCompanion](reasonable-companion/) for running Reason 14 (`Reason Rack Plugin.vst3`) on Linux with Bottles, Wine Staging, and yabridge.

## What is included

- `bottles/reason14-bottle.yml`: Bottles configuration matching the working prefix (`win64`, Windows 10, Gaming environment, DXVK, VKD3D, Vulkan renderer, fsync, `WINE_RT=1`, and Windows runtimes/fonts).
- `setup.sh`: checks system packages, imports the bottle config into Bottles, runs the Reason 14 installer, registers the VST3 folder with yabridge, and installs desktop launchers.
- `scripts/reason14`: launches standalone Reason 14 with `WINE_RT=1`.
- `scripts/reason-companion`: launches official Reason Companion with `powershell.exe=d` and `--disable-gpu --disable-gpu-compositing --no-sandbox` so the Electron window opens reliably under Wine.
- `reasonable-companion/`: bundled CLI and Tk GUI for batch-downloading Reason+ sound packs directly into the bottle.

## Requirements

- **Wine Staging 10+ / 11+**: tested with `wine-staging` 11.23 (originally set up on Wine 11.11).
- **yabridge (`new-wine10-embedding` branch)**: required for Wine 10 and 11. Stock yabridge 5.1.1 breaks plugin embedding on current Wine.
  - Arch Linux (AUR): `yabridge-wine10-git` and `yabridgectl-wine10-git`.
- **Bottles**: Flatpak (`com.usebottles.bottles`) or native package.
- **Realtime audio & PipeWire**: `realtime-privileges`, `pipewire`, `pipewire-pulse`, `pipewire-jack`, `pipewire-alsa`.
- **Python 3.9+**: needed for `setup.sh` config handling and `reasonable-companion/` (Tkinter optional for the GUI).

Arch Linux package install example:

```bash
yay -S --needed wine-staging yabridge-wine10-git yabridgectl-wine10-git realtime-privileges tk
sudo gpasswd -a "$USER" realtime
flatpak install flathub com.usebottles.bottles
```

- Log out and back in after adding your user to `realtime` (`ulimit -r` should be non-zero, `98` on Arch).

## Setup

- If you prefer to set everything up manually without running any scripts, see [ZERO_SCRIPT_SETUP.md](ZERO_SCRIPT_SETUP.md).
- Download this repository (or clone it) and download `Install Reason 14.exe` from Reason Studios.
- Create the `Reason14` bottle, run the installer, configure yabridge, and install launchers in one step:

```bash
chmod +x setup.sh
./setup.sh --installer ~/Downloads/Install\ Reason\ 14.exe
```

- If you want to create the bottle first and run the installer separately (for example through Bottles GUI **Run Executable**), run `./setup.sh` without `--installer`, install Reason 14 into the bottle, then run `./setup.sh` once more afterward so it updates the prefix for host Wine and syncs yabridge.
- Manual alternative for creating the bottle in Bottles GUI: open the top-right menu, pick **Import**, click **Import a Bottle backup**, choose **Configuration**, and select `bottles/reason14-bottle.yml`.
- If Reason Companion came as a separate installer in your download, run `./setup.sh --installer /path/to/Reason\ Companion.exe` (or run it in the same bottle via Bottles GUI).
- Start Reason Companion with `reason-companion` to sign in and install any Rack Extensions or Optional Devices (ensure `~/.local/bin` is on your `PATH`).
- Download Reason+ sound packs cleanly from Linux with Reasonable Companion:

```bash
reasonable-companion-gui
# or CLI:
reasonable-companion --login -v
```

- If you skipped wrappers (`--no-wrappers`) or `~/.local/bin` is not in `PATH`, run `python3 reasonable-companion/reasonable_companion_gui.py` or `python3 reasonable-companion/download_packs.py --login -v` directly from this folder.

- In your DAW (Bitwig Studio, Reaper, etc.), add `~/.vst3` to your VST3 plug-in locations and rescan.
  - In Bitwig Studio, setting plug-in hosting mode to **Individually** keeps any single plugin crash isolated.

## Notes and fixes

- **Do not set `WINEPREFIX` globally**: leave `WINEPREFIX` out of `~/.bashrc` and `~/.config/environment.d/*.conf`. A global `WINEPREFIX` forces yabridge to run every plugin in that prefix and causes `Reason.rpcp is missing` errors.
- **Reason Companion flags**: the Electron app hangs or shows a blank window under Wine without `WINEDLLOVERRIDES="powershell.exe=d"` and `--disable-gpu --disable-gpu-compositing --no-sandbox` (handled by `scripts/reason-companion`).
- **First DAW scan timeout**: running `WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -u` in the bottle before opening your DAW avoids slow first-scan updates (handled by `setup.sh`).
- **Browser and UI scaling**: `setup.sh` sets `editor_disable_host_scaling = true` for `Reason Rack Plugin.so` in `~/.vst3/yabridge/yabridge.toml` (with Wine DPI at `96`) so Reason's browser resizes cleanly inside Bitwig and other DAWs.
- **Loading samples from Linux folders**: if Reason cannot load samples outside `drive_c`, open `winecfg` for the bottle, go to **Drives**, and map a drive letter such as `S:` to your Linux sample folder.
- **Custom bottle location**: if your bottle lives outside the default Bottles folder, pass `--prefix /path/to/bottle` to `setup.sh` or export `REASON_PREFIX=/path/to/bottle` when running `reason14` / `reason-companion`. If using Flatpak Bottles with an external drive, grant folder access with `flatpak override --user --filesystem=/path/to/folder com.usebottles.bottles`.
