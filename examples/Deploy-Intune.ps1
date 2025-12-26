<#
.SYNOPSIS
    Microsoft Intune deployment script for EDID Collector

.DESCRIPTION
    This script is packaged as an Intune Win32 app or PowerShell script.
    It installs the EDID collector with Azure Blob Storage backend.

.NOTES
    Intune Configuration:
    - Platform: Windows 10 and later
    - Script type: PowerShell
    - Run this script using the logged on credentials: No
    - Enforce script signature check: No (or sign the script)
    - Run script in 64-bit PowerShell: Yes

    Detection Rule (Custom Script):
    Test-Path "C:\ProgramData\EDIDCollector\Get-MonitorEDID.ps1"

    Remediation Script:
    This script
#>

[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$installPath = "C:\ProgramData\EDIDCollector"

try {
    Write-Host "Intune EDID Collector Deployment Starting..." -ForegroundColor Cyan

    # Configuration - UPDATE THESE VALUES
    $azureStorageAccount = "yourstorageaccount"
    $azureContainer = "edid-data"
    $azureSasToken = "?sv=2021-06-08&ss=b&srt=sco&sp=racwdli&se=2025-12-31T23:59:59Z&st=2024-01-01T00:00:00Z&spr=https&sig=PLACEHOLDER"

    # Embedded scripts (to avoid dependency on external files)
    $collectionScript = @'
# Get-MonitorEDID.ps1 content would be embedded here
# For production, either:
# 1. Download from secure blob storage
# 2. Embed entire script content
# 3. Package as Intune Win32 app with all files
'@

    # For this example, we'll download from Azure Blob
    $downloadUrl = "https://$azureStorageAccount.blob.core.windows.net/deployment/EDIDCollector/"

    # Create installation directory
    if (-not (Test-Path $installPath)) {
        New-Item -ItemType Directory -Path $installPath -Force | Out-Null
    }

    # Download collector script
    Write-Host "Downloading collector components..."
    $webClient = New-Object System.Net.WebClient

    $files = @("Get-MonitorEDID.ps1")
    foreach ($file in $files) {
        $url = "$downloadUrl$file$azureSasToken"
        $dest = Join-Path $installPath $file
        $webClient.DownloadFile($url, $dest)
        Write-Host "  Downloaded: $file"
    }

    # Create configuration
    $config = @{
        FileShare = @{
            Enabled = $false
        }
        Webhook = @{
            Enabled = $false
        }
        AzureBlob = @{
            Enabled = $true
            StorageAccount = $azureStorageAccount
            Container = $azureContainer
            SasToken = $azureSasToken
        }
    }

    $configPath = Join-Path $installPath "config.json"
    $config | ConvertTo-Json -Depth 10 | Out-File -FilePath $configPath -Encoding UTF8

    # Create scheduled task
    Write-Host "Creating scheduled task..."

    $taskName = "EDID Monitor Data Collection"
    $scriptPath = Join-Path $installPath "Get-MonitorEDID.ps1"

    # Remove existing task
    $existingTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($existingTask) {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
    }

    $trigger = New-ScheduledTaskTrigger -Daily -At "09:00"
    $action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-ExecutionPolicy Bypass -NoProfile -WindowStyle Hidden -File `"$scriptPath`""
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RunOnlyIfNetworkAvailable
    $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description "Collects monitor EDID data for Intune devices" | Out-Null

    Write-Host "✓ EDID Collector installed successfully" -ForegroundColor Green

    # Create registry marker for Intune detection
    $regPath = "HKLM:\SOFTWARE\EDIDCollector"
    if (-not (Test-Path $regPath)) {
        New-Item -Path $regPath -Force | Out-Null
    }
    Set-ItemProperty -Path $regPath -Name "Installed" -Value 1
    Set-ItemProperty -Path $regPath -Name "Version" -Value "1.0.0"
    Set-ItemProperty -Path $regPath -Name "InstallDate" -Value (Get-Date -Format "yyyy-MM-dd HH:mm:ss")

    exit 0
}
catch {
    Write-Error "Intune deployment failed: $_"
    exit 1
}
