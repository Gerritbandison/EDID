<#
.SYNOPSIS
    NinjaOne deployment script for EDID Collector

.DESCRIPTION
    This script is designed to run from NinjaOne's scripting platform.
    It downloads the collector files from a central location and installs them.

.NOTES
    NinjaOne Configuration:
    - Run as: SYSTEM
    - Supports: Windows 10+, Server 2016+
    - Script Type: PowerShell

    Create Custom Fields in NinjaOne:
    - EDID_FileShare (Text) - UNC path for collection
    - EDID_WebhookUrl (Text) - Optional webhook URL
    - EDID_Enabled (Checkbox) - Enable/disable collection
#>

param(
    [Parameter(Mandatory=$false)]
    [string]$SourceUrl = "\\yourserver\share\EDIDCollector",

    [Parameter(Mandatory=$false)]
    [string]$CollectionPath = $env:EDID_FileShare,

    [Parameter(Mandatory=$false)]
    [string]$WebhookUrl = $env:EDID_WebhookUrl
)

$ErrorActionPreference = "Stop"

try {
    Write-Host "NinjaOne EDID Collector Deployment Starting..." -ForegroundColor Cyan

    # Check if enabled
    if ($env:EDID_Enabled -eq $false) {
        Write-Host "EDID Collection is disabled for this device (EDID_Enabled = false)"
        exit 0
    }

    # Create temp directory
    $tempDir = "$env:TEMP\EDIDCollector_$(Get-Date -Format 'yyyyMMddHHmmss')"
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

    # Download files from central location
    Write-Host "Downloading collector files from $SourceUrl..."
    Copy-Item "$SourceUrl\Get-MonitorEDID.ps1" -Destination $tempDir -Force
    Copy-Item "$SourceUrl\Install-EDIDCollector.ps1" -Destination $tempDir -Force

    # Build configuration from NinjaOne custom fields
    $config = @{
        FileShare = @{
            Enabled = [bool]$CollectionPath
            Path = $CollectionPath
        }
        Webhook = @{
            Enabled = [bool]$WebhookUrl
            Url = $WebhookUrl
        }
        AzureBlob = @{
            Enabled = $false
        }
    }

    # Save configuration
    $configPath = Join-Path $tempDir "config.json"
    $config | ConvertTo-Json -Depth 10 | Out-File -FilePath $configPath -Encoding UTF8

    # Run installer
    Write-Host "Installing EDID Collector..."
    $installScript = Join-Path $tempDir "Install-EDIDCollector.ps1"
    & $installScript -ConfigJson ($config | ConvertTo-Json -Depth 10 -Compress)

    # Cleanup
    Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue

    # Run first collection immediately
    Write-Host "Running initial collection..."
    Start-ScheduledTask -TaskName "EDID Monitor Data Collection"
    Start-Sleep -Seconds 5

    # Verify
    $taskInfo = Get-ScheduledTaskInfo -TaskName "EDID Monitor Data Collection"
    Write-Host "Last Run: $($taskInfo.LastRunTime)"
    Write-Host "Last Result: $($taskInfo.LastTaskResult)"

    if ($taskInfo.LastTaskResult -eq 0) {
        Write-Host "✓ EDID Collector installed and tested successfully!" -ForegroundColor Green
        exit 0
    }
    else {
        Write-Warning "Installation completed but first run returned code: $($taskInfo.LastTaskResult)"
        exit 1
    }
}
catch {
    Write-Error "Deployment failed: $_"
    exit 1
}
