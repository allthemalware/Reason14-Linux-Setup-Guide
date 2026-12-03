# Reason 14 VST3 on Linux (Zero-Script Setup)

Manual setup guide for running Reason 14 (`Reason Rack Plugin.vst3`) on Linux using Bottles GUI, Wine Staging, and yabridge without running any repository scripts.

## Requirements

- **Wine Staging 10+ / 11+**: tested with `wine-staging` 11.23 (originally set up on Wine 11.11).
- **yabridge (`new-wine10-embedding` branch)**: stock yabridge 5.1.1 breaks plugin embedding on Wine 10 and 11.
  - Arch Linux (AUR): `yabridge-wine10-git` and `yabridgectl-wine10-git`.
- **Bottles**: Flatpak (`com.usebottles.bottles`) or native package.
- **Realtime audio & PipeWire**: `realtime-privileges`, `pipewire`, `pipewire-pulse`, `pipewire-jack`, `pipewire-alsa`.

Arch Linux install example:

```bash
yay -S --needed wine-staging yabridge-wine10-git yabridgectl-wine10-git realtime-privileges
sudo gpasswd -a "$USER" realtime
flatpak install flathub com.usebottles.bottles
```

- Log out and back in after adding your user to `realtime` (`ulimit -r` should print `98` on Arch).

## 1. Create the Bottle

- **Option A (import the bottle config)**:
  - Open Bottles, click the top-right menu, pick **Import**, click **Import a Bottle backup**, choose **Configuration**, and select `bottles/reason14-bottle.yml`.
- **Option B (create from scratch in Bottles GUI)**:
  - Click **Create a new bottle**, name it `Reason14`, select **Gaming**, and click **Create**.
  - Open the `Reason14` bottle, go to **Dependencies**, and install `vcredist2015`, `vcredist2019`, `vcredist2022`, `vcredist6`, `vcredist6sp6`, `d3dx11`, `d3dcompiler_42`, `d3dcompiler_46`, `webview2`, `ie8_kb2936068`, `dotnet40`, `dotnet48`, and `allfonts` (the Gaming preset already includes `d3dx9`, `msls31`, `arial32`, `times32`, `courie32`, `d3dcompiler_43`, `d3dcompiler_47`, `mono`, and `gecko`).
  - Open **Settings** and configure:
    - **Synchronization**: `fsync` (or `ntsync` if available).
    - **Display**: **Renderer** = `Vulkan`, **Screen Scaling (DPI)** = `96`.
    - **Environment Variables**: add `WINE_RT` = `1`.
    - **Drives** (optional, for samples outside `drive_c`): map a drive letter such as `S:` to your Linux samples directory.

## 2. Install Reason 14

- In the `Reason14` bottle, click **Run Executable** and select `Install Reason 14.exe`.
- If your download includes a separate Reason Companion installer `.exe`, run it inside the same `Reason14` bottle using **Run Executable**.
- Note the bottle folder path (for Flatpak Bottles, the default path is `~/.var/app/com.usebottles.bottles/data/bottles/bottles/Reason14`; click **Browse Files** in Bottles if unsure).

## 3. Initialize for Host Wine and Sync yabridge

Replace `/path/to/Reason14` with your bottle path:

```bash
WINEPREFIX="/path/to/Reason14" WINEDLLOVERRIDES="mscoree,mshtml=" WINEDEBUG=-all wineboot -u
WINEPREFIX="/path/to/Reason14" wineserver -w
yabridgectl add "/path/to/Reason14/drive_c/Program Files/Common Files/VST3"
yabridgectl sync
```

- Create or edit `~/.vst3/yabridge/yabridge.toml` so Reason's browser resizes properly in Bitwig and other DAWs:

```toml
["Reason Rack Plugin.so"]
editor_disable_host_scaling = true
```

## 4. Sign In and Install Content

- Reason Companion is an Electron app that hangs or shows a blank window under Wine unless `powershell.exe` is disabled and GPU compositing flags are passed:
  - **In Bottles GUI**: open **Settings** -> **DLL Overrides** and add `powershell.exe` set to `Disabled`. Then under **Programs**, open the `⋮` menu on Reason Companion -> **Change Launch Options** -> **Command Arguments**, and set `--disable-gpu --disable-gpu-compositing --no-sandbox`.
  - **Or in a terminal** (depending on the installer version, the executable is either in `drive_c/Program Files/Propellerhead/Reason Companion/Reason Companion.exe` or under `drive_c/users/USER/AppData/Local/Programs/{reason-companion-app,reason-plus-companion-app}/`; check `drive_c/users` for `steamuser` or your Linux username):

```bash
WINEPREFIX="/path/to/Reason14" WINEDLLOVERRIDES="powershell.exe=d" \
  wine "/path/to/Reason14/drive_c/users/USER/AppData/Local/Programs/reason-companion-app/Reason Companion.exe" \
  --disable-gpu --disable-gpu-compositing --no-sandbox
```

- Sign in through Reason Companion to authorize your account and install Rack Extensions or Optional Devices.
- To batch-download Reason+ sound packs without the Electron UI, use [ReasonableCompanion](https://github.com/allthemalware/ReasonableCompanion) against the same bottle prefix.

## 5. Use in Your DAW or Standalone

- In your DAW (Bitwig Studio, Reaper, etc.), add `~/.vst3` to your VST3 plug-in locations and rescan.
  - In Bitwig Studio, setting plug-in hosting mode to **Individually** keeps any single plugin crash isolated.
- **Do not set `WINEPREFIX` globally** in `~/.bashrc` or `~/.config/environment.d/*.conf`. A global `WINEPREFIX` forces yabridge to run every plugin in that prefix and causes `Reason.rpcp is missing` errors.
- To launch standalone Reason 14 from a terminal:

```bash
WINEPREFIX="/path/to/Reason14" WINE_RT=1 \
  wine "/path/to/Reason14/drive_c/Program Files/Propellerhead/Reason 14/Reason.exe"
```
