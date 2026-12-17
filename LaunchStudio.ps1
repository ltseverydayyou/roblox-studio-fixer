$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSCommandPath
$log = Join-Path $root 'LaunchStudio.log'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Roblox Studio Fixer.lnk'
$roots = @("$env:LOCALAPPDATA\Roblox\Versions", "$env:ProgramFiles\Roblox\Versions")
$check = $args.Count -eq 1 -and $args[0] -eq '--launcher-check'
$offline = $args.Count -eq 1 -and $args[0] -eq '--launcher-check-offline'

function Write-Log([string]$message) {
    try {
        if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 262144) {
            Move-Item -LiteralPath $log -Destination "$log.old" -Force
        }
        Add-Content -LiteralPath $log -Value ("{0:u} {1}" -f (Get-Date), $message) -Encoding UTF8
    } catch {}
}

function Test-RobloxSignature([string]$path) {
    try {
        $sig = Get-AuthenticodeSignature -FilePath $path
        return ($sig.Status -eq 'Valid' -and $sig.SignerCertificate.GetNameInfo([System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false) -eq 'Roblox Corporation')
    } catch {
        return $false
    }
}

function Get-Studio([string]$preferred) {
    $items = foreach ($dir in $roots) {
        if (Test-Path -LiteralPath $dir) {
            foreach ($folder in Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue) {
                if ($folder.Name -notmatch '^version-[0-9a-f]+$') { continue }
                $path = Join-Path $folder.FullName 'RobloxStudioBeta.exe'
                if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
                $file = Get-Item -LiteralPath $path
                $v = $file.VersionInfo
                [PSCustomObject]@{
                    Path = $path
                    Build = $folder.Name
                    Version = [version]($v.FileVersion -replace '\s', '' -replace ',', '.')
                    Preferred = [int]($folder.Name -eq $preferred)
                    UserInstall = [int]($dir -eq $roots[0])
                }
            }
        }
    }

    foreach ($item in @($items | Sort-Object -Property @{Expression='Version';Descending=$true}, @{Expression='Preferred';Descending=$true}, @{Expression='UserInstall';Descending=$true})) {
        if (Test-RobloxSignature $item.Path) { return $item }
        Write-Log "Skipping executable with invalid Roblox signature: $($item.Path)"
    }
}

function New-StartInfo([string]$exe, [string[]]$launchArgs) {
    $si = New-Object Diagnostics.ProcessStartInfo
    $si.FileName = $exe
    $si.WorkingDirectory = Split-Path -Parent $exe
    $si.UseShellExecute = $false
    $si.EnvironmentVariables.Remove('__COMPAT_LAYER')
    if ($launchArgs.Count) {
        $quoted = foreach ($arg in $launchArgs) {
            if ($arg -match '["\r\n]') { throw 'Invalid Studio launch argument.' }
            '"' + ($arg -replace '(\\+)$','$1$1') + '"'
        }
        $si.Arguments = $quoted -join ' '
    }
    return $si
}

function Restore-Shortcut($bytes) {
    if (!$bytes) { return }
    try {
        $current = if (Test-Path -LiteralPath $shortcut) { [IO.File]::ReadAllBytes($shortcut) }
        if (!$current -or [Convert]::ToBase64String([byte[]]$bytes) -ne [Convert]::ToBase64String([byte[]]$current)) {
            [IO.File]::WriteAllBytes($shortcut, [byte[]]$bytes)
            Write-Log 'Restored custom Start Menu shortcut after installation.'
        }
    } catch {
        Write-Log "Could not restore custom shortcut: $($_.Exception.Message)"
    }
}

$latest = $null
if (!$offline) {
    try {
        $latest = Invoke-RestMethod -Uri 'https://clientsettingscdn.roblox.com/v2/client-version/WindowsStudio64' -TimeoutSec 6
        if ($latest.clientVersionUpload -notmatch '^version-[0-9a-f]+$' -or $latest.version -notmatch '^\d+\.\d+\.\d+\.\d+$') {
            throw 'Unexpected Studio release metadata.'
        }
        Write-Log "Official Studio release: $($latest.version) ($($latest.clientVersionUpload))"
    } catch {
        Write-Log "Version check failed; using local installation: $($_.Exception.Message)"
        $latest = $null
    }
}

$studio = Get-Studio $latest.clientVersionUpload
$needsUpdate = !$studio -or ($latest -and $studio.Version -lt [version]$latest.version)
if ($check -or $offline) {
    if (!$studio) { throw 'No signed Studio installation found.' }
    $si = New-StartInfo $studio.Path @()
    [PSCustomObject]@{
        Selected = $studio.Path
        Version = $studio.Version.ToString()
        OfficialVersion = $latest.version
        UpdateRequired = [bool]$needsUpdate
        Signature = 'Valid Roblox Corporation'
        CompatibilityLayerRemoved = !$si.EnvironmentVariables.ContainsKey('__COMPAT_LAYER')
    } | ConvertTo-Json -Compress
    exit 0
}

if ($needsUpdate -and !(Get-Process -Name RobloxStudioBeta,RobloxStudioInstaller -ErrorAction SilentlyContinue)) {
    $mutex = New-Object Threading.Mutex($false, 'Local\RobloxStudioLaunchRepairUpdate')
    $locked = $false
    $installer = $null
    $shortcutBytes = $null
    $launchedByInstaller = $false
    try {
        try { $locked = $mutex.WaitOne(120000) } catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { throw 'Another Studio update is still running.' }
        $studio = Get-Studio $latest.clientVersionUpload
        if ((!$studio -or ($latest -and $studio.Version -lt [version]$latest.version)) -and !(Get-Process -Name RobloxStudioBeta,RobloxStudioInstaller -ErrorAction SilentlyContinue)) {
            if (Test-Path -LiteralPath $shortcut) { $shortcutBytes = [IO.File]::ReadAllBytes($shortcut) }
            $installer = Join-Path $env:TEMP ("RobloxStudioInstaller-{0}.exe" -f [guid]::NewGuid().ToString('N'))
            Write-Log 'Downloading official Studio installer.'
            Invoke-WebRequest -Uri 'https://setup.rbxcdn.com/RobloxStudioInstaller.exe' -OutFile $installer -UseBasicParsing -TimeoutSec 30
            if (!(Test-RobloxSignature $installer)) { throw 'Installer does not have a valid Roblox Corporation signature.' }
            $proc = [Diagnostics.Process]::Start((New-StartInfo $installer @()))
            $deadline = (Get-Date).AddMinutes(5)
            while (!$proc.HasExited -and (Get-Date) -lt $deadline) {
                Start-Sleep -Seconds 1
                $proc.Refresh()
            }
            if (!$proc.HasExited) { throw 'Studio installer is still running; open Studio after it finishes.' }
            Write-Log "Installer exit code: $($proc.ExitCode)"
            $deadline = (Get-Date).AddSeconds(30)
            do {
                $studio = Get-Studio $latest.clientVersionUpload
                if ($studio -and (!$latest -or $studio.Version -ge [version]$latest.version)) { break }
                Start-Sleep -Seconds 2
            } while ((Get-Date) -lt $deadline)
            $launchedByInstaller = [bool](Get-Process -Name RobloxStudioBeta -ErrorAction SilentlyContinue)
        }
    } catch {
        Write-Log "Update failed: $($_.Exception.Message)"
    } finally {
        Restore-Shortcut $shortcutBytes
        if ($installer -and (Test-Path -LiteralPath $installer)) {
            Remove-Item -LiteralPath $installer -Force -ErrorAction SilentlyContinue
        }
        if ($locked) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
    $studio = Get-Studio $latest.clientVersionUpload
    if ($launchedByInstaller -and !$args.Count) {
        Write-Log 'Studio already launched by official installer.'
        exit 0
    }
} elseif ($needsUpdate) {
    Write-Log 'Update deferred because Studio or its installer is already running.'
}

if (!$studio) { throw 'No signed Roblox Studio installation found.' }
Write-Log "Launching $($studio.Version): $($studio.Path)"
[Diagnostics.Process]::Start((New-StartInfo $studio.Path $args)) | Out-Null
