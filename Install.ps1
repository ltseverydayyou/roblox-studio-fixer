param(
    [string]$Destination = (Join-Path $env:LOCALAPPDATA 'RobloxStudioFixer'),
    [string]$ShortcutPath = (Join-Path ([Environment]::GetFolderPath('Programs')) 'Roblox Studio Fixer.lnk')
)
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'LaunchStudio.ps1'
if (!(Test-Path -LiteralPath $source -PathType Leaf)) { throw 'Extract the entire ZIP before installing.' }
New-Item -ItemType Directory -Path $Destination -Force | Out-Null
$launcher = Join-Path $Destination 'LaunchStudio.ps1'
if ([IO.Path]::GetFullPath($source) -ne [IO.Path]::GetFullPath($launcher)) {
    Copy-Item -LiteralPath $source -Destination $launcher -Force
}
New-Item -ItemType Directory -Path (Split-Path -Parent $ShortcutPath) -Force | Out-Null
$link = (New-Object -ComObject WScript.Shell).CreateShortcut($ShortcutPath)
$link.TargetPath = Join-Path $PSHOME 'powershell.exe'
$link.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' + $launcher + '"'
$link.WorkingDirectory = $Destination
$link.Description = 'Launch Roblox Studio without an inherited compatibility layer'
$link.Save()
Write-Host "Installed Roblox Studio Fixer: $ShortcutPath"
