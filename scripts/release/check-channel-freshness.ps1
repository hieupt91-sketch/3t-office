# Read-only check for update channel freshness on VPS, LAN share, and local builds.
# Usage: powershell -NoProfile -NonInteractive -File scripts\release\check-channel-freshness.ps1 [-Channel pilot] [-Share <path>] [-OutDir <path>]
# ASCII only: Windows PowerShell 5.1 reads BOM-less scripts in the ANSI code page.
param(
    [string]$Channel = "pilot",
    [string]$Share = "\\192.168.1.252\company1\Software\VNOffice",
    [string]$OutDir = "E:\VNOffice-dist",
    [int]$TimeoutSec = 15
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$pythonCommand = Get-Command python -ErrorAction SilentlyContinue
$pythonPath = $null
if ($pythonCommand) {
    $pythonPath = $pythonCommand.Source
}

function Display-Version([string]$Version) {
    if ([string]::IsNullOrWhiteSpace($Version)) {
        return "unavailable"
    }
    return $Version
}

function Get-ChannelVersion([string]$Label, [string]$PathOrUrl) {
    try {
        if ($Label -eq "VPS") {
            $response = Invoke-WebRequest -UseBasicParsing -Uri $PathOrUrl -TimeoutSec $TimeoutSec
            $rawJson = $response.Content
        } else {
            if (-not (Test-Path -LiteralPath $PathOrUrl -PathType Leaf)) {
                throw "channel pointer file is not available"
            }
            $rawJson = Get-Content -LiteralPath $PathOrUrl -Raw
        }
        $payload = $rawJson | ConvertFrom-Json
        $version = [string]$payload.version
        if ([string]::IsNullOrWhiteSpace($version)) {
            throw "channel pointer has no version"
        }
        return $version
    } catch {
        Write-Warning ("{0} unreachable: {1}" -f $Label, $_.Exception.Message)
        return $null
    }
}

function Compare-Versions([string]$Left, [string]$Right) {
    if ([string]::IsNullOrWhiteSpace($pythonPath)) {
        return $null
    }
    $compareCode = "import sys; from adapters.updater.manifest import compare_versions; print(compare_versions(sys.argv[1], sys.argv[2]))"
    $result = $null
    $compareExitCode = 0
    Push-Location -LiteralPath $repo
    try {
        $result = & $pythonPath -c $compareCode $Left $Right 2>$null
        $compareExitCode = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    if ($compareExitCode -ne 0) {
        return $null
    }
    $number = 0
    if (-not [int]::TryParse(([string]$result).Trim(), [ref]$number)) {
        return $null
    }
    return $number
}

function Get-BuiltVersion {
    try {
        $candidates = @(Get-ChildItem -LiteralPath $OutDir -Directory -ErrorAction Stop |
            ForEach-Object {
                $match = [regex]::Match($_.Name, '^VNOffice-((?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))$')
                if (-not $match.Success) {
                    return
                }
                [PSCustomObject]@{
                    Path = $_.FullName
                    Version = $match.Groups[1].Value
                }
            })
    } catch {
        Write-Warning ("Built output unavailable: {0}" -f $_.Exception.Message)
        return $null
    }
    if ($candidates.Count -eq 0) {
        Write-Warning ("Built output unavailable: no VNOffice-x.y.z directory in {0}" -f $OutDir)
        return $null
    }

    $latest = $candidates[0]
    foreach ($candidate in ($candidates | Select-Object -Skip 1)) {
        $comparison = Compare-Versions $candidate.Version $latest.Version
        if ($null -eq $comparison) {
            Write-Warning "Could not compare built versions with adapters.updater.manifest.compare_versions"
            return $null
        }
        if ($comparison -gt 0) {
            $latest = $candidate
        }
    }
    return [string]$latest.Version
}

if ($Channel -notmatch '^[a-z][a-z0-9-]{0,31}$') {
    Write-Warning "Invalid channel name"
    exit 3
}
if ($TimeoutSec -lt 1) {
    Write-Warning "TimeoutSec must be at least 1"
    exit 3
}
if ([string]::IsNullOrWhiteSpace($pythonPath)) {
    Write-Warning "Python unavailable; cannot reuse adapters.updater.manifest.compare_versions"
    exit 3
}

$vpsUrl = "https://office.3tcomputer.com/updates/channels/$Channel.json"
$lanPath = Join-Path $Share ("updates\channels\{0}.json" -f $Channel)
$vpsVersion = Get-ChannelVersion "VPS" $vpsUrl
$lanVersion = Get-ChannelVersion "LAN" $lanPath
$builtVersion = Get-BuiltVersion

Write-Host ""
Write-Host ("{0,-15} | {1,-15} | {2,-15}" -f "VPS", "LAN", "built")
Write-Host ("{0,-15} | {1,-15} | {2,-15}" -f (Display-Version $vpsVersion), (Display-Version $lanVersion), (Display-Version $builtVersion))

$hasUnavailableValue = ([string]::IsNullOrWhiteSpace($vpsVersion) -or
    [string]::IsNullOrWhiteSpace($lanVersion) -or
    [string]::IsNullOrWhiteSpace($builtVersion))
$isStale = $false
if (-not $hasUnavailableValue) {
    $vpsVsLan = Compare-Versions $vpsVersion $lanVersion
    $vpsVsBuilt = Compare-Versions $vpsVersion $builtVersion
    if ($null -eq $vpsVsLan -or $null -eq $vpsVsBuilt) {
        Write-Warning "Could not compare channel versions with adapters.updater.manifest.compare_versions"
        $hasUnavailableValue = $true
    } else {
        if ($vpsVsLan -lt 0) {
            Write-Warning ("CANH BAO: VPS {0} dang tut hau LAN {1}." -f $vpsVersion, $lanVersion)
            $isStale = $true
        }
        if ($vpsVsBuilt -lt 0) {
            Write-Warning ("CANH BAO: VPS {0} dang tut hau ban build {1}." -f $vpsVersion, $builtVersion)
            $isStale = $true
        }
    }
}

if ($hasUnavailableValue -or $isStale) {
    exit 3
}
exit 0
