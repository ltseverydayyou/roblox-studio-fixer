$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSCommandPath
$log = Join-Path $root 'LaunchStudio.log'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Roblox Studio Fixer.lnk'
$roots = @("$env:LOCALAPPDATA\Roblox\Versions", "$env:ProgramFiles\Roblox\Versions")
$x86 = [Environment]::GetEnvironmentVariable("ProgramFiles(x86)")
if ($x86) { $roots += (Join-Path $x86 "Roblox\Versions") }
$roots = @($roots | Select-Object -Unique)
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

function Save-OwnedShortcuts {
    $paths = @($shortcut)
    foreach ($base in @([Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('CommonPrograms'))) {
        if ($base) { $paths += (Join-Path $base 'Roblox\Roblox Studio.lnk') }
    }
    $saved = @{}
    $shell = New-Object -ComObject WScript.Shell
    foreach ($path in ($paths | Select-Object -Unique)) {
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $link = $shell.CreateShortcut($path)
        if ($link.Arguments -match ('(?i)-File\s+"' + [regex]::Escape($PSCommandPath) + '"(?:\s|$)')) {
            $saved[$path] = [IO.File]::ReadAllBytes($path)
        }
    }
    return $saved
}

function Restore-Shortcuts($saved) {
    if (!$saved) { return }
    foreach ($path in $saved.Keys) {
        try {
            $current = if (Test-Path -LiteralPath $path) { [IO.File]::ReadAllBytes($path) }
            $bytes = [byte[]]$saved[$path]
            if (!$current -or [Convert]::ToBase64String($bytes) -ne [Convert]::ToBase64String([byte[]]$current)) {
                [IO.File]::WriteAllBytes($path, $bytes)
                Write-Log "Restored fixer shortcut after installation: $path"
            }
        } catch { Write-Log "Could not restore shortcut: $($_.Exception.Message)" }
    }
}

function Repair-StaleInstallerStatus {
    if (Get-Process -Name RobloxStudioBeta,RobloxStudioInstaller -ErrorAction SilentlyContinue) { return }
    $status = Join-Path $env:LOCALAPPDATA 'Roblox\RobloxStudioInstaller\InstallerInfo.log'
    if (!(Test-Path -LiteralPath $status -PathType Leaf)) { return }
    $last = Get-Content -LiteralPath $status -Tail 1 -ErrorAction Stop
    if ($last -notmatch '^\d+\s+IN_PROGRESS\s+(\d+)\b') { return }
    $previous = Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue
    if ($previous -and $previous.ProcessName -match '^RobloxStudio') { return }
    $backup = Join-Path $root ("InstallerInfo.stale-{0}.log" -f [guid]::NewGuid().ToString('N'))
    Move-Item -LiteralPath $status -Destination $backup
    Write-Log "Archived stale Studio installer status: $backup"
}

function Test-Elevated {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Wait-InstallerStudio {
    $deadline = (Get-Date).AddSeconds(20)
    do {
        $processes = @(Get-Process -Name RobloxStudioBeta -ErrorAction SilentlyContinue)
        if (!$processes.Count) { return $false }
        foreach ($process in $processes) {
            $process.Refresh()
            if ($process.MainWindowHandle -ne 0 -and $process.Responding) { return $true }
        }
        Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $deadline)
    return [bool](Get-Process -Name RobloxStudioBeta -ErrorAction SilentlyContinue)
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
    $savedShortcuts = $null
    $installerDirectory = $null
    $launchedByInstaller = $false
    try {
        try { $locked = $mutex.WaitOne(120000) } catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { throw 'Another Studio update is still running.' }
        $studio = Get-Studio $latest.clientVersionUpload
        if ((!$studio -or ($latest -and $studio.Version -lt [version]$latest.version)) -and !(Get-Process -Name RobloxStudioBeta,RobloxStudioInstaller -ErrorAction SilentlyContinue)) {
            if (Test-Elevated) { throw 'Open Roblox Studio Fixer from the Start menu normally, not as administrator, to repair the Studio installation.' }
            Repair-StaleInstallerStatus
            $savedShortcuts = Save-OwnedShortcuts
            $installerDirectory = Join-Path $env:TEMP ("RobloxStudioFixer-{0}" -f [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $installerDirectory -Force | Out-Null
            $installer = Join-Path $installerDirectory 'RobloxStudioInstaller.exe'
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
            $launchedByInstaller = Wait-InstallerStudio
        }
    } catch {
        Write-Log "Update failed: $($_.Exception.Message)"
    } finally {
        Restore-Shortcuts $savedShortcuts
        if ($installer -and (Test-Path -LiteralPath $installer)) {
            Remove-Item -LiteralPath $installer -Force -ErrorAction SilentlyContinue
        }
        if ($installerDirectory -and (Test-Path -LiteralPath $installerDirectory) -and !(Get-ChildItem -LiteralPath $installerDirectory -Force)) {
            Remove-Item -LiteralPath $installerDirectory -Force -ErrorAction SilentlyContinue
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

if (!$studio) {
    $message = 'No signed Roblox Studio installation found. Open the fixer normally to install Studio, or install Studio from the official Roblox website.'
    Write-Log $message
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show($message, 'Roblox Studio Fixer')
    exit 1
}
Write-Log "Launching $($studio.Version): $($studio.Path)"
[Diagnostics.Process]::Start((New-StartInfo $studio.Path $args)) | Out-Null
