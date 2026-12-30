# Roblox Studio Fixer

A small Windows launcher for Roblox Studio that works around a startup problem where Studio closes immediately, sometimes before showing a window.

## Download

[Download the latest release](https://github.com/ltseverydayyou/roblox-studio-fixer/releases/latest)

1. Download `Roblox-Studio-Fixer.zip` from the release.
2. Extract the archive. If Windows blocks the scripts, right-click the ZIP, select Properties, choose Unblock if present, then extract again.
3. Double-click `Install.cmd`.
4. Open **Roblox Studio Fixer** from the Start menu.

Requires Windows 10 or 11 and Windows PowerShell 5.1. No administrator access is required for the fixer itself; Roblox's official installer may request elevation.

## Why Studio sometimes closes immediately

Windows can pass the environment variable `__COMPAT_LAYER` to child processes. It can contain application compatibility settings such as `DisableDXMaximizedWindowedMode`. In the environment where this tool was developed, Roblox Studio would sometimes close during startup when launched with an inherited compatibility layer.

The fix starts the official Roblox Studio executable with the variable removed from its **child-process environment only**:

```powershell
$si = New-Object Diagnostics.ProcessStartInfo
$si.FileName = $exe
$si.UseShellExecute = $false
$si.EnvironmentVariables.Remove('__COMPAT_LAYER')
[Diagnostics.Process]::Start($si) | Out-Null
```

This does not delete the variable from Windows, modify compatibility registry settings, patch Studio binaries, or alter Roblox authentication. Other applications keep their existing environment. This is a targeted workaround, not a universal fix for every possible Studio startup crash.

## Automatic Studio updates

The launcher checks Roblox's official version endpoint at startup, looks for installed Studio versions under LocalAppData and Program Files, and selects the newest correctly signed Roblox executable. If a newer release is available, it attempts to run the official signed installer. If the version check fails, the newest valid installed version is used. It avoids starting an update while Studio or its installer is already running.

The fixer uses its own Start menu entry and does not replace ordinary Studio shortcuts or protocol handlers. Starting with v1.0.1, the installer also detects and migrates older fixer shortcuts that still point into %LOCALAPPDATA%\Roblox\StudioLaunchRepair (or its later standalone equivalent). The repaired launcher lives in %LOCALAPPDATA%\RobloxStudioFixer, so clearing the Roblox folder does not delete it. The original shortcut is backed up; if the shared Start Menu shortcut is not writable, use the separate fixer shortcut instead.

If an interrupted Studio installation leaves a stale IN_PROGRESS installer marker, the fixer archives that marker only when no Studio or installer process is running. It will install the official signed version using the normal Windows user account; open the fixer normally rather than as administrator. Other Roblox files, account data, and system-wide compatibility settings are not cleared.

## Troubleshooting

Run these commands from the installed fixer directory:

```powershell
powershell -NoProfile -File .\LaunchStudio.ps1 --launcher-check
powershell -NoProfile -File .\LaunchStudio.ps1 --launcher-check-offline
```

Both commands report the selected executable and version without starting Studio or installing updates. Logs are written to `%LOCALAPPDATA%\RobloxStudioFixer\LaunchStudio.log`.

If Studio still crashes, inspect its own logs under `%LOCALAPPDATA%\Roblox\logs`; unrelated GPU, driver, authentication, and installation problems require separate diagnosis.

## Uninstall

Run `Uninstall.cmd` from the extracted archive. This removes the fixer's Start menu shortcut and files from its own installation directory. Original migrated shortcuts are restored if they still point to the fixer. Roblox Studio and Windows compatibility settings are not removed. Archived installer status logs are retained for troubleshooting.

## Verification

The original workaround and latest-version selection were tested on Windows. The v1.0.1 repair addresses a deleted LocalAppData Roblox folder, a stale installer status, and a startup crash reporting missing mimalloc integration. On Windows 11 the official signed Studio 0.751.0.7511608 installation and a normal-user launcher with its inherited compatibility variable removed reached a responsive Studio window. The release includes the same repair practices.

Unofficial community utility; not affiliated with Roblox Corporation.
