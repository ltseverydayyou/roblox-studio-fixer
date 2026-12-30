param(
    [string]$Destination = (Join-Path $env:LOCALAPPDATA 'RobloxStudioFixer'),
    [string]$ShortcutPath = (Join-Path ([Environment]::GetFolderPath('Programs')) 'Roblox Studio Fixer.lnk'),
    [string[]]$LegacyShortcutPaths = @(
        (Join-Path ([Environment]::GetFolderPath('Programs')) 'Roblox\Roblox Studio.lnk'),
        (Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'Roblox\Roblox Studio.lnk')
    )
)
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'LaunchStudio.ps1'
if (!(Test-Path -LiteralPath $source -PathType Leaf)) { throw 'Extract the entire ZIP before installing.' }
New-Item -ItemType Directory -Path $Destination -Force | Out-Null
$launcher = Join-Path $Destination 'LaunchStudio.ps1'
if ([IO.Path]::GetFullPath($source) -ne [IO.Path]::GetFullPath($launcher)) {
    Copy-Item -LiteralPath $source -Destination $launcher -Force
}
$shell = New-Object -ComObject WScript.Shell
$windowsPowerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' + $launcher + '"'
$icon = Get-ChildItem -Path "$env:LOCALAPPDATA\Roblox\Versions\version-*\RobloxStudioBeta.exe", "$env:ProgramFiles\Roblox\Versions\version-*\RobloxStudioBeta.exe" -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
function Set-FixerShortcut([string]$path) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
    $link = $shell.CreateShortcut($path)
    $link.TargetPath = $windowsPowerShell
    $link.Arguments = $arguments
    $link.WorkingDirectory = $Destination
    $link.Description = 'Launch Roblox Studio without an inherited compatibility layer'
    if ($icon) { $link.IconLocation = $icon.FullName + ',0' }
    $link.Save()
}
Set-FixerShortcut $ShortcutPath
$legacyLaunchers = @(
    (Join-Path $env:LOCALAPPDATA 'Roblox\StudioLaunchRepair\LaunchStudio.ps1'),
    (Join-Path $env:LOCALAPPDATA 'StudioLaunchRepair\LaunchStudio.ps1')
)
$manifest = Join-Path $Destination 'LegacyShortcuts.json'
$migrations = @()
if (Test-Path -LiteralPath $manifest) { $migrations = @(Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json) }
foreach ($path in ($LegacyShortcutPaths | Select-Object -Unique)) {
    if (!$path -or $path -eq $ShortcutPath -or !(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    try {
        $link = $shell.CreateShortcut($path)
        $isLegacy = $false
        foreach ($legacy in $legacyLaunchers) {
            if ($link.Arguments -match ('(?i)-File\s+"' + [regex]::Escape($legacy) + '"(?:\s|$)')) { $isLegacy = $true }
        }
        if (!$isLegacy) { continue }
        if (!($migrations | Where-Object Path -eq $path)) {
            $backup = Join-Path $Destination ("LegacyShortcut-{0}.lnk" -f [guid]::NewGuid().ToString('N'))
            Copy-Item -LiteralPath $path -Destination $backup
            $migrations += [pscustomobject]@{ Path=$path; Backup=$backup }
            ConvertTo-Json -InputObject @($migrations) | Set-Content -LiteralPath $manifest -Encoding UTF8
        }
        Set-FixerShortcut $path
        Write-Host "Repaired legacy Studio shortcut: $path"
    } catch { Write-Warning "Could not migrate $path. The separate Roblox Studio Fixer shortcut is ready. $($_.Exception.Message)" }
}
Write-Host "Installed Roblox Studio Fixer: $ShortcutPath"
