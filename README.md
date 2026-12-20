# SetupTools

Windows setup and optimization scripts for **activations**, **permanent installations**, and machines running **Unreal Engine** / **TouchDesigner**. Goals: fewer interruptions, less power waste, and more stability (e.g. no 3rd‑party security daemons, sensible power and update behavior).

Run scripts **as Administrator** where noted (the GUI handles this for you). Each .bat still works on its own by double-clicking it.

---

## GUI and config

- **Run-SetupTools-GUI.bat** — Opens the SetupTools GUI (dark theme). It asks for Administrator once when it opens. Steps are grouped in a category tree (Session and login, Performance, Security, Desktop, Hardware); tick a category to select all its steps, and select a step to see what it does. Restart time and extra Defender paths are under **Options**. Pick a **Preset** (LED wall / public install, Render node, Office PC, or your saved defaults) to tick a typical set; presets only tick boxes, so untick anything before running. Click **Run selected** and the steps run hidden as a to-do list on the right, each with a status icon, its own progress bar and a live status line, ending green (OK), yellow (warning) or red (failed); click a step to see its output. Steps that ask questions (Auto Login) run first, so you can answer them and walk away. A step that ends yellow or red gets a **Fix** menu: run it again, open the right Settings page or tool (Disk Management for a blank drive, the GPU vendor's driver page, Reliability Monitor, ...), or tick the step that fixes it. **Undo selected** puts the ticked steps back to the Windows defaults (read-only checks have nothing to undo). Explorer restarts once at the end if needed.
- **SetupTools-GUI.ps1** — PowerShell script that builds the form and runs the selected batch files.
- **config.json** — Defaults for the GUI: which checkboxes are checked and the default **Restart time** (e.g. `04:00`). Edit this file to pre-fill your preferred options; the GUI loads it on start. Use **Save default** in the GUI to write the current choices back to `config.json`.

Example **config.json**:

```json
{
  "defaults": {
    "autoLogin": false,
    "autoDnd": false,
    "restartSchedule": false,
    "restartTime": "04:00",
    "disableGameBar": true,
    "disableInterruptions": true,
    "powerPerformance": true,
    "defenderExclusions": true,
    "stability": true,
    "autoTimeZone": true,
    "taskbarMainOnly": true,
    "darkMode": true,
    "hardwareCheck": true
  }
}
```

### Updating (field PCs: no GitHub account needed)
- **Update** button in the GUI, or **Update\update-setuptools.bat**: gets the latest SetupTools from the public repo with no GitHub login and no GitHub Desktop. A git clone does `git pull`; a ZIP copy downloads the latest release (or `main` if there are no releases) and copies it over the folder. Your `config.json` is always kept. ZIP installs record what they got in `version.txt`.
- **Never sign in to GitHub with a personal or admin account on field PCs.** SetupTools is public, so no login is needed. For private repos, use a read-only field account with per-PC tokens.

---

## Tools

### Windows Install (skip the Microsoft account screen)
- **make-autounattend.bat** — Creates `autounattend.xml` for a Windows 11 install USB: setup creates a local account and skips the "Let's add your Microsoft account" screens, the internet requirement and the privacy questions. Language, region, keyboard and disk choice stay manual. Writes straight to the USB if one is plugged in. The file holds the account password (Base64, not encrypted) and is git-ignored. See **README.txt** in the folder, including the Shift+F10 fallback.

### Microsoft Account
- **switch-to-local-account.bat** — Makes sure the signed-in user is an offline (local) account. If it's a Microsoft account, opens Settings > Accounts > Your info and lists the "Sign in with a local account instead" steps (Windows has no supported command for the switch). Files, apps and settings stay; re-run Auto Login afterwards if used. No admin needed. On by default in the GUI (shows yellow until switched).
- **stop-account-prompts.bat** — Turns off "Let's finish setting up your device", the welcome experience after updates, and Start / Settings account notifications. No admin needed. On by default in the GUI.
- **allow-account-prompts.bat** — Undo.

### Boot Interruptions
- **disable-boot-interruptions.bat** — Blocks every screen that can stop an unattended PC on boot or sign-in, for **all** users (every existing profile plus the default profile new users copy):
  - no Startup Repair / Automatic Repair screen after a power cut (`bcdedit` recoveryenabled No, bootstatuspolicy IgnoreAllFailures)
  - no "Let's finish setting up your device" / Microsoft account / backup screens after updates, and no welcome experience
  - no privacy-settings screen after updates, no first sign-in animation (official policies)
  - no "Set up Windows Hello / PIN" prompt (official policy), no Ctrl+Alt+Del before sign-in
  *Run as Administrator.* On by default in the GUI.
- **enable-boot-interruptions.bat** — Undo.

For the Microsoft account screen during a fresh install, see **Windows Install** below.

### Backup Prompts
- **disable-backup-prompts.bat** — Opts out of OneDrive folder backup (official `KFMBlockOptIn` policy: no offer to move Desktop/Documents/Pictures into OneDrive, which avoids file locks on project folders) and Windows Backup settings sync and its prompts ("Do not sync" policy), and hides backup nudges in File Explorer and the Start menu. OneDrive itself keeps working. *Run as Administrator.* On by default in the GUI.
- **enable-backup-prompts.bat** — Undo.

### Auto Login
- **enable-auto-login.bat** — Windows logs in automatically after reboot. Accounts with no password are detected and not asked for one. Otherwise it checks the password (3 tries) and saves it **encrypted** as an LSA secret (the same storage Sysinternals Autologon uses), never in plain text, and removes any plain-text copy left by older versions (re-run it on PCs set up before). Also turns off the Windows 11 "Windows Hello only" setting that blocks auto-login and reports failure to the GUI. Administrators can still recover the password, so use a dedicated account. *Run as Administrator.*
- **disable-auto-login.bat** — Turns auto-login off and deletes the saved password (encrypted and any plain-text copy).

### Auto Do Not Disturb
- **enable-auto-dnd.bat** — Do Not Disturb all day, every day. Windows' own DND schedule can't cover a full 24 hours, so this turns toast notifications off instead (Notifications master switch + the "Turn off toast notifications" user policy). It stays set after restarts, so nothing runs at startup; it also removes the old `DoNotDisturb.bat` from Startup, which Windows could flag with a prompt at logon.
- **disable-auto-dnd.bat** — Turns notifications back on.
- **scripts\DoNotDisturb.bat** — The registry changes used by the installer.

### Auto Restart Schedule
- **schedule-restart.bat** — Prompts for a time (e.g. `04:00`), creates a **daily** scheduled task named **Restart PC** that runs `shutdown.exe /r /f` at that time. Runs as SYSTEM, so it fires even when nobody is logged in. Never expires. *Run as Administrator.*
- **cancel-restart.bat** — Deletes the **Restart PC** scheduled task.

### Disable Game Bar
- **disable-game-bar.bat** — Disables Xbox Game Bar, “Record what happened,” and Game DVR via registry (AllowAutoGameMode, AppCaptureEnabled, GameDVR_Enabled, AllowGameDVR). *Run as Administrator* for the machine-wide policy.
- **enable-game-bar.bat** — Undo: Game Bar and Game DVR back to Windows defaults.

### Disable Interruptions
- **disable-interruptions.bat** — No sleep / no display-off on AC; disables tips, suggestions, and the Windows welcome experience (registry). Reduces pop-ups and screen blanking during long runs.
- **undo-disable-interruptions.bat** — Undo: Windows default timeouts on AC (display 10 min, sleep 30 min, disks 20 min) and tips back on.

### Power and Performance
- **power-and-performance.bat** — For always-on PCs: High performance plan (created from Windows' template if missing, and verified), minimum processor state 5% / maximum 100% on AC (full boost under load, cooler idle = less wear), never sleep / hibernate / display or disk off on AC, USB selective suspend and PCIe link power saving off, Fast Startup and hibernation off (every boot fully reinitializes drivers and the GPU). Fails visibly if the plan can't be set. *Run as Administrator.*
- **undo-power-and-performance.bat** — Undo: Balanced plan, Fast Startup and hibernation back on. *Run as Administrator.*

### Defender Exclusions
- **defender-exclusions-unreal-touchdesigner.bat** — Adds Windows Defender exclusions for Unreal and TouchDesigner (processes, common install paths, .uasset/.umap). Reduces scans and file locks. *Run as Administrator.*
- **remove-defender-exclusions.bat** — Undo: removes those exclusions (the GUI's Undo also removes the extra paths from Options). *Run as Administrator.*

### Stability
- **stability-settings.bat** — Turns off Delivery Optimization (no uploading to other PCs); sets visual effects to “best performance” and disables some animations. *Run as Administrator* for delivery optimization.
- **undo-stability-settings.bat** — Undo: Delivery Optimization and visual effects back to Windows defaults. *Run as Administrator.*

### File Explorer Setup
- **file-explorer-setup.bat** — Shows file extensions and pins the Startup folder to Quick Access (only if it isn't pinned yet, since pinning toggles). No admin needed. On by default in the GUI.
- **undo-file-explorer-setup.bat** — Undo: hides file extensions again and unpins Startup.

### Windows Clutter
- **disable-windows-clutter.bat** — For every user (existing profiles + the default profile new users copy):
  - **Widgets** off: the bottom-left taskbar weather/news icon and its hover popup (official "Allow widgets" policy; where a PC locks that policy, the Windows Web Experience Pack behind Widgets is uninstalled instead — the undo script opens its Store page)
  - **Search:** no AI "search highlights", no web/Bing or cloud results (official policies); taskbar search box kept
  - **Copilot** off (policy)
  - **Hints:** no lock-screen "fun facts, tips and tricks", tips and suggestions, suggested content in Settings, or "Learn about this picture" desktop icon
  *Run as Administrator.* On by default in the GUI.
- **enable-windows-clutter.bat** — Undo.

### Windows AI
- **disable-click-to-do.bat** — Turns off Click to Do (Windows key + click AI actions on Copilot+ PCs) with Microsoft's official `DisableClickToDo` policy, for the whole PC and the current user. Pro / Enterprise / Education; harmless on PCs without Click to Do. *Run as Administrator.* On by default in the GUI.
- **enable-click-to-do.bat** — Undo.

### Desktop Preferences
- **set-time-zone-automatically.bat** — Turns on *Set time zone automatically* and time sync. Also turns on Location services, which Windows needs to detect the time zone. *Run as Administrator.*
- **set-time-zone-manually.bat** — Undo: turns off automatic time zone (Location services and time sync are left on). *Run as Administrator.*
- **disable-taskbar-all-displays.bat** — Turns off *Show my taskbar on all displays* (taskbar on the main display only) and restarts Explorer.
- **enable-taskbar-all-displays.bat** — Undo.
- **enable-dark-mode.bat** — Sets Windows and apps to dark mode.
- **enable-light-mode.bat** — Undo: light mode (the Windows default).

### Hardware Check
- **check-hardware.bat** — Read-only health check for the known gotchas on modern hardware. Each line is OK / INFO / WARN / FAIL:
  - **CPU:** Intel 13th/14th gen i7/i9 (and i5-13600/14600) on microcode older than 0x12F (permanent degradation bug); Ryzen 7000 X3D on a pre-mid-2023 BIOS (SoC voltage burn-out); BIOS age.
  - **GPU:** PCIe link below full width (x1/x4/x8 instead of x16: reseat, riser, slot, BIOS); driver over a year old; Resizable BAR; 12VHPWR connector reminder on 4080/4090/5080/5090; GPU timeout setting.
  - **RAM:** running speed vs rated, mixed modules, 4 DDR5 sticks at high XMP/EXPO speed.
  - **Storage:** drive health, wear and temperature (Administrator), Samsung 990 Pro / 980 Pro firmware bugs, TRIM, system drive under 15% free.
  - **Last 30 days:** fatal / corrected hardware errors (WHEA), blue screens, unexpected shutdowns, GPU driver resets.
  - **Power:** High performance plan active.
  Exits non-zero on any FAIL, so it shows red in the GUI.

### Windows Update
- **disable-auto-updates.bat** — Stops Windows Update from downloading, installing and restarting on its own, skips driver updates (keeps your GPU driver), and pins the current Windows version so no feature upgrade arrives. Uses the official Windows Update policies (Pro / Enterprise / Education; Home ignores some). Update manually now and then. *Run as Administrator.* On by default in the GUI.
- **scheduled-updates.bat** `[HH:MM] ["Every day" | weekday]` — Alternative to manual-only: updates download in the background but install and restart **only** at the maintenance time (whole hours), every day or on one weekday. Still no driver updates or feature upgrades. In the GUI: "Scheduled update window" (off by default; pick it *or* "No automatic updates"), using the Restart / maintenance time and Update day options. *Run as Administrator.*
- **enable-auto-updates.bat** — Undo either mode: back to normal automatic updates.
- **show-safety.bat** `[HH:MM]` — For public-facing installs (LED walls): Microsoft Store app auto-updates off, no update restart notifications, active hours at the 18-hour maximum, Windows automatic maintenance and Defender scheduled scans moved to one maintenance time (the GUI uses the daily restart time; default 04:00) at low CPU, and no wake timers. *Run as Administrator.* On by default in the GUI.
- **undo-show-safety.bat** — Undo.
- **README.txt** — Explains Active hours, Pause updates, and restart options (no full control via script on all editions).
- **open-update-settings.bat** — Opens **Settings > Windows Update**.

### Reminders
- **README.txt** — Checklist for things that **can’t** be set from Windows: BIOS (e.g. auto power recovery, Wake on LAN, XMP), 3rd‑party antivirus, OneDrive, cooling, etc.
- **show-reminders.bat** — Opens the reminders README in Notepad.

---

## Quick reference

| Goal                    | Tool / action                                      |
|-------------------------|----------------------------------------------------|
| **Use the GUI**         | Run **Run-SetupTools-GUI.bat**                     |
| Auto logon after reboot | Auto Login → enable-auto-login.bat (Admin)         |
| Do Not Disturb at logon | Auto Do Not Disturb → enable-auto-dnd.bat          |
| Daily restart at 04:00 | Auto Restart Schedule → schedule-restart.bat       |
| No Game Bar / DVR       | Disable Game Bar → disable-game-bar.bat            |
| No sleep/interruptions  | Disable Interruptions + Power and Performance     |
| Fewer Defender scans    | Defender Exclusions → defender-exclusions-… (Admin)|
| No update uploads       | Stability → stability-settings.bat (Admin)        |
| Auto time zone, taskbar, dark mode | Desktop Preferences → the three .bat files |
| Hardware gotchas / x16? | Hardware Check → check-hardware.bat                |
| Update / restart control| Windows Update → open-update-settings + README    |
| BIOS / manual checklist | Reminders → show-reminders.bat / README            |

---

## Requirements

- Windows 10/11.
- Administrator rights for: Auto Login, Auto Restart Schedule, Disable Game Bar (policy), Power and Performance, Defender Exclusions, Stability (Delivery Optimization), automatic time zone.
