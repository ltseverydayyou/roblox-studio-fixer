# Roblox Studio Fixer

A small Windows launcher for Roblox Studio that works around a startup problem where Studio closes immediately, sometimes before showing a window.

## Download

[Download the latest release](https://gitlab.com/ltseverydayyou/roblox-studio-fixer/-/releases/permalink/latest)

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

The fixer uses its own Start menu entry and does not replace your normal Studio shortcuts or protocol handlers. Launching Studio by other methods does not necessarily apply the compatibility workaround. The fixer updates Roblox Studio, not its own scripts.

## Troubleshooting

Run these commands from the installed fixer directory:

```powershell
powershell -NoProfile -File .\LaunchStudio.ps1 --launcher-check
powershell -NoProfile -File .\LaunchStudio.ps1 --launcher-check-offline
```

Both commands report the selected executable and version without starting Studio or installing updates. Logs are written to `%LOCALAPPDATA%\RobloxStudioFixer\LaunchStudio.log`.

If Studio still crashes, inspect its own logs under `%LOCALAPPDATA%\Roblox\logs`; unrelated GPU, driver, authentication, and installation problems require separate diagnosis.

## Uninstall

Run `Uninstall.cmd` from the extracted archive. This removes the fixer's Start menu shortcut and files from its own installation directory. Roblox Studio and Windows compatibility settings are not removed.

## Verification

The original workaround and latest-version selection were tested on Windows with Roblox Studio 0.751.0.7511587. Online/offline selection and launching the signed Studio executable were verified. A future Studio update through the installer has not yet been verified end-to-end.

Unofficial community utility; not affiliated with Roblox Corporation.
