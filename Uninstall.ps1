param(
    [string]$Destination = (Join-Path $env:LOCALAPPDATA 'RobloxStudioFixer'),
    [string]$ShortcutPath = (Join-Path ([Environment]::GetFolderPath('Programs')) 'Roblox Studio Fixer.lnk')
)
$ErrorActionPreference = 'Stop'
$launcher = Join-Path $Destination 'LaunchStudio.ps1'
if (Test-Path -LiteralPath $ShortcutPath) {
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($ShortcutPath)
    if ($link.Arguments -like ('*-File "' + $launcher + '"')) {
        Remove-Item -LiteralPath $ShortcutPath -Force
    }
}
foreach ($name in 'LaunchStudio.ps1','LaunchStudio.log','LaunchStudio.log.old') {
    $path = Join-Path $Destination $name
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force }
}
if ((Test-Path -LiteralPath $Destination -PathType Container) -and !(Get-ChildItem -LiteralPath $Destination -Force)) {
    Remove-Item -LiteralPath $Destination
}
Write-Host 'Roblox Studio Fixer uninstalled.'
