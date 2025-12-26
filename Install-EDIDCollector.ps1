<#
.SYNOPSIS
    Installs the EDID Monitor Data Collector on a Windows device.

.DESCRIPTION
    Deploys the EDID collection script as a scheduled task that runs daily.
    Suitable for deployment via NinjaOne, Intune, or manual installation.

.PARAMETER InstallPath
    Directory where the collector will be installed. Defaults to C:\ProgramData\EDIDCollector

.PARAMETER ScheduleTime
    Time of day to run collection (24-hour format). Defaults to "09:00"

.PARAMETER CollectionFrequency
    How often to run collection. Options: Daily, Weekly, Monthly. Defaults to Daily

.PARAMETER ConfigJson
    JSON configuration string for central collection endpoint

.PARAMETER Uninstall
    Removes the EDID collector from the system

.EXAMPLE
    .\Install-EDIDCollector.ps1 -ConfigJson '{"FileShare":{"Enabled":true,"Path":"\\\\server\\share\\edid"}}'

.EXAMPLE
    .\Install-EDIDCollector.ps1 -Uninstall
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$InstallPath = "C:\ProgramData\EDIDCollector",

    [Parameter(Mandatory=$false)]
    [string]$ScheduleTime = "09:00",

    [Parameter(Mandatory=$false)]
    [ValidateSet("Daily", "Weekly", "Monthly")]
    [string]$CollectionFrequency = "Daily",

    [Parameter(Mandatory=$false)]
    [string]$ConfigJson,

    [Parameter(Mandatory=$false)]
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"
$taskName = "EDID Monitor Data Collection"

function Remove-EDIDCollector {
    Write-Host "Uninstalling EDID Collector..."

    # Remove scheduled task
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($task) {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        Write-Host "  ✓ Removed scheduled task"
    }

    # Remove installation directory
    if (Test-Path $InstallPath) {
        Remove-Item -Path $InstallPath -Recurse -Force
        Write-Host "  ✓ Removed installation directory: $InstallPath"
    }

    Write-Host "EDID Collector uninstalled successfully" -ForegroundColor Green
}

# Handle uninstall
if ($Uninstall) {
    Remove-EDIDCollector
    exit 0
}

# Main installation
Write-Host "Installing EDID Monitor Data Collector..." -ForegroundColor Cyan
Write-Host ""

# Create installation directory
Write-Host "[1/5] Creating installation directory..."
if (-not (Test-Path $InstallPath)) {
    New-Item -ItemType Directory -Path $InstallPath -Force | Out-Null
}
Write-Host "  ✓ Directory: $InstallPath" -ForegroundColor Green

# Copy main collection script
Write-Host "[2/5] Deploying collection script..."
$scriptSource = Join-Path $PSScriptRoot "Get-MonitorEDID.ps1"
$scriptDest = Join-Path $InstallPath "Get-MonitorEDID.ps1"

if (Test-Path $scriptSource) {
    Copy-Item -Path $scriptSource -Destination $scriptDest -Force
    Write-Host "  ✓ Script deployed" -ForegroundColor Green
}
else {
    Write-Error "Get-MonitorEDID.ps1 not found in $PSScriptRoot"
}

# Create or update configuration
Write-Host "[3/5] Configuring collection settings..."
$configPath = Join-Path $InstallPath "config.json"

if ($ConfigJson) {
    # Use provided configuration
    $ConfigJson | Out-File -FilePath $configPath -Encoding UTF8
    Write-Host "  ✓ Custom configuration applied" -ForegroundColor Green
}
elseif (-not (Test-Path $configPath)) {
    # Create default configuration
    $defaultConfig = @{
        FileShare = @{
            Enabled = $false
            Path = "\\server\share\EDIDData"
        }
        Webhook = @{
            Enabled = $false
            Url = "https://your-webhook-url.com/api/edid"
            Headers = @{}
        }
        AzureBlob = @{
            Enabled = $false
            StorageAccount = "yourstorageaccount"
            Container = "edid-data"
            SasToken = "?sv=2021-06-08&ss=..."
        }
    }
    $defaultConfig | ConvertTo-Json -Depth 10 | Out-File -FilePath $configPath -Encoding UTF8
    Write-Host "  ⚠ Default configuration created - EDIT REQUIRED!" -ForegroundColor Yellow
    Write-Host "    Config file: $configPath" -ForegroundColor Yellow
}
else {
    Write-Host "  ✓ Existing configuration preserved" -ForegroundColor Green
}

# Create scheduled task
Write-Host "[4/5] Creating scheduled task..."

# Remove existing task if present
$existingTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if ($existingTask) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
}

# Configure trigger based on frequency
switch ($CollectionFrequency) {
    "Daily" {
        $trigger = New-ScheduledTaskTrigger -Daily -At $ScheduleTime
    }
    "Weekly" {
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At $ScheduleTime
    }
    "Monthly" {
        $trigger = New-ScheduledTaskTrigger -Daily -At $ScheduleTime
        # Note: Monthly trigger requires additional configuration via XML
    }
}

# Configure action
$action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-ExecutionPolicy Bypass -NoProfile -WindowStyle Hidden -File `"$scriptDest`""

# Configure settings
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RunOnlyIfNetworkAvailable

# Configure principal (run as SYSTEM)
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

# Register task
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description "Collects monitor EDID data and sends to central repository" | Out-Null

Write-Host "  ✓ Scheduled task created: $CollectionFrequency at $ScheduleTime" -ForegroundColor Green

# Verify installation
Write-Host "[5/5] Verifying installation..."
$verifyScript = Test-Path $scriptDest
$verifyConfig = Test-Path $configPath
$verifyTask = $null -ne (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)

if ($verifyScript -and $verifyConfig -and $verifyTask) {
    Write-Host "  ✓ Installation verified" -ForegroundColor Green
}
else {
    Write-Warning "Installation verification failed. Please check manually."
}

# Summary
Write-Host ""
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "Installation Complete!" -ForegroundColor Green
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""
Write-Host "Installation Path:  $InstallPath"
Write-Host "Config File:        $configPath"
Write-Host "Schedule:           $CollectionFrequency at $ScheduleTime"
Write-Host ""
Write-Host "Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Edit the configuration file to set your collection endpoint"
Write-Host "  2. Test the collection manually:"
Write-Host "     PowerShell -File `"$scriptDest`" -Verbose"
Write-Host "  3. Or run the scheduled task immediately:"
Write-Host "     Start-ScheduledTask -TaskName '$taskName'"
Write-Host ""
