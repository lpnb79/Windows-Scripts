# ===================================================
#   Windows 11 Package Update Manager (numbered list)
# ===================================================

$LogFile = Join-Path $PSScriptRoot 'winget_update_log.txt'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Write-Log($msg) {
    "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg | Add-Content -Path $LogFile
}

# Runs `winget upgrade`, parses the table, returns one object per upgradable package.
function Get-WingetUpgrades {
    $raw = winget upgrade --include-unknown --accept-source-agreements 2>$null

    # winget's progress spinner uses bare carriage returns; keep only the text after the last one
    $lines = @($raw | ForEach-Object { ($_ -split "`r")[-1] })

    # Find the header row to learn where each column starts
    $headerIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^Name\s+Id\s+Version') { $headerIdx = $i; break }
    }
    if ($headerIdx -lt 0) { return @() }

    $script:TableHeader = $lines[$headerIdx]
    $idCol  = $script:TableHeader.IndexOf('Id')
    $verCol = $script:TableHeader.IndexOf('Version')

    $pkgs = @()
    # +2 skips the "-----" separator line
    for ($i = $headerIdx + 2; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        # Table ends at a blank line or the "N upgrades available." footer
        if ([string]::IsNullOrWhiteSpace($line) -or $line -match '^\d+ upgrades? available') { break }
        if ($line.Length -lt $verCol) { continue }

        $pkgs += [pscustomobject]@{
            Name = $line.Substring(0, $idCol).Trim()
            Id   = $line.Substring($idCol, $verCol - $idCol).Trim()
            Line = $line
        }
    }
    return $pkgs
}

Write-Host "==================================================="
Write-Host "  Windows 11 Package Update Manager"
Write-Host "==================================================="
Write-Host ""
Write-Host "Checking for available updates..."

$pkgs = @(Get-WingetUpgrades)

if ($pkgs.Count -eq 0) {
    Write-Host ""
    Write-Host "No updates available."
    Read-Host "`nPress Enter to exit"
    exit
}

# 1. Display numbered list
Write-Host ""
Write-Host ("      " + $script:TableHeader)
for ($i = 0; $i -lt $pkgs.Count; $i++) {
    Write-Host ("{0,4}) {1}" -f ($i + 1), $pkgs[$i].Line)
}
Write-Host ""

# 2. Prompt user for action
Write-Host "Choose an option:"
Write-Host "[1] Update EVERYTHING automatically"
Write-Host "[2] Update SPECIFIC program(s) by number"
Write-Host "[3] Exit without updating"
Write-Host ""
$choice = Read-Host "Enter choice (1, 2, or 3)"

switch ($choice) {
    '1' {
        Write-Host "`nUpdating all programs..."
        Write-Log "STARTED: Bulk upgrade all apps"
        winget upgrade --all --include-unknown
        Write-Log "FINISHED: Bulk upgrade process completed (exit code $LASTEXITCODE)"
        Write-Host "`nAll updates completed. Start and finish logged to: $LogFile"
    }
    '2' {
        $sel  = Read-Host "`nEnter item number(s) to update (e.g. 2  or  1,3,5)"
        $nums = $sel -split '[,\s]+' | Where-Object { $_ -match '^\d+$' } |
                ForEach-Object { [int]$_ } | Select-Object -Unique

        if (-not $nums) { Write-Host "No valid numbers entered. No changes made." }

        foreach ($n in $nums) {
            if ($n -lt 1 -or $n -gt $pkgs.Count) {
                Write-Host "Skipping invalid number: $n" -ForegroundColor Yellow
                continue
            }
            $p = $pkgs[$n - 1]
            Write-Host "`nUpdating [$n] $($p.Name) ($($p.Id))..."
            Write-Log "STARTED: Upgrading $($p.Name) ($($p.Id))"
            winget upgrade --id $p.Id --exact
            Write-Log "FINISHED: Upgrade of $($p.Name) ($($p.Id)) completed (exit code $LASTEXITCODE)"
        }
        if ($nums) { Write-Host "`nDone. Results logged to: $LogFile" }
    }
    default {
        Write-Host "`nExiting. No changes made."
    }
}

Read-Host "`nPress Enter to exit"
