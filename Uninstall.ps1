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
$manifest = Join-Path $Destination 'LegacyShortcuts.json'
if (Test-Path -LiteralPath $manifest) {
    $shell = New-Object -ComObject WScript.Shell
    $remaining = @()
    foreach ($item in @(Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json)) {
        try {
            if (Test-Path -LiteralPath $item.Path) {
                $link = $shell.CreateShortcut($item.Path)
                if ($link.Arguments -match ('(?i)-File\s+"' + [regex]::Escape($launcher) + '"(?:\s|$)')) {
                    Copy-Item -LiteralPath $item.Backup -Destination $item.Path -Force
                }
            }
            if (Test-Path -LiteralPath $item.Backup) { Remove-Item -LiteralPath $item.Backup -Force }
        } catch {
            $remaining += $item
            Write-Warning "Could not restore $($item.Path): $($_.Exception.Message)"
        }
    }
    if ($remaining.Count) {
        ConvertTo-Json -InputObject @($remaining) | Set-Content -LiteralPath $manifest -Encoding UTF8
        Write-Warning 'Some migrated shortcuts could not be restored. Fix their permissions and rerun Uninstall.cmd.'
        exit 1
    }
    Remove-Item -LiteralPath $manifest -Force
}
foreach ($name in 'LaunchStudio.ps1','LaunchStudio.log','LaunchStudio.log.old') {
    $path = Join-Path $Destination $name
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force }
}
if ((Test-Path -LiteralPath $Destination -PathType Container) -and !(Get-ChildItem -LiteralPath $Destination -Force)) {
    Remove-Item -LiteralPath $Destination
}
Write-Host 'Roblox Studio Fixer uninstalled.'
