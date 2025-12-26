<#
.SYNOPSIS
    Collects monitor EDID data from all connected displays and sends it to a central location.

.DESCRIPTION
    Queries WMI for monitor EDID information, decodes the binary data to extract
    manufacturer, model, serial number, and manufacturing date. Collects contextual
    information and sends it to a configured endpoint (file share, webhook, or Azure Blob).

.NOTES
    Author: EDID Collection System
    Version: 1.0.0
    Requires: PowerShell 5.1 or higher
    Runs with: System/Admin privileges (for WMI access)
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$ConfigPath = "$PSScriptRoot\config.json",

    [Parameter(Mandatory=$false)]
    [switch]$OutputOnly
)

#region Helper Functions

function Get-EDIDManufacturer {
    param([byte[]]$EDID)

    if ($EDID.Length -lt 10) { return "Unknown" }

    # Manufacturer ID is in bytes 8-9 (compressed ASCII)
    $mfgID = ([int]$EDID[8] -shl 8) -bor $EDID[9]

    $char1 = [char]((($mfgID -shr 10) -band 0x1F) + 64)
    $char2 = [char]((($mfgID -shr 5) -band 0x1F) + 64)
    $char3 = [char](($mfgID -band 0x1F) + 64)

    return "$char1$char2$char3"
}

function Get-EDIDProductCode {
    param([byte[]]$EDID)

    if ($EDID.Length -lt 12) { return $null }

    # Product code is in bytes 10-11 (little-endian)
    return ([int]$EDID[11] -shl 8) -bor $EDID[10]
}

function Get-EDIDSerialNumber {
    param([byte[]]$EDID)

    if ($EDID.Length -lt 16) { return $null }

    # Serial number is in bytes 12-15 (little-endian)
    $serial = ([int]$EDID[15] -shl 24) -bor ([int]$EDID[14] -shl 16) -bor ([int]$EDID[13] -shl 8) -bor $EDID[12]

    if ($serial -eq 0) { return $null }
    return $serial
}

function Get-EDIDManufactureDate {
    param([byte[]]$EDID)

    if ($EDID.Length -lt 18) { return $null }

    # Week of manufacture (byte 16), Year (byte 17)
    $week = $EDID[16]
    $year = 1990 + $EDID[17]

    if ($week -eq 0) {
        return "$year"
    } else {
        return "Week $week, $year"
    }
}

function Get-EDIDDisplayName {
    param([byte[]]$EDID)

    if ($EDID.Length -lt 128) { return $null }

    # Parse 18-byte descriptors (starting at byte 54)
    for ($i = 54; $i -lt 126; $i += 18) {
        # Check if this is a display name descriptor (type 0xFC)
        if ($EDID[$i] -eq 0x00 -and $EDID[$i+1] -eq 0x00 -and $EDID[$i+3] -eq 0xFC) {
            $nameBytes = $EDID[($i+5)..($i+17)]
            $name = [System.Text.Encoding]::ASCII.GetString($nameBytes).Trim([char]0x0A, [char]0x00, [char]0x20)
            if ($name) { return $name }
        }
    }

    return $null
}

function Get-EDIDResolution {
    param([byte[]]$EDID)

    if ($EDID.Length -lt 128) { return $null }

    # Get preferred timing (first detailed timing descriptor at byte 54)
    if ($EDID[54] -ne 0x00 -or $EDID[55] -ne 0x00) {
        $hActive = (([int]$EDID[58] -band 0xF0) -shl 4) -bor $EDID[56]
        $vActive = (([int]$EDID[61] -band 0xF0) -shl 4) -bor $EDID[59]

        if ($hActive -gt 0 -and $vActive -gt 0) {
            return "${hActive}x${vActive}"
        }
    }

    return $null
}

function Send-ToFileShare {
    param(
        [string]$Path,
        [object]$Data
    )

    try {
        $filename = "$($Data.ComputerName)_$(Get-Date -Format 'yyyyMMdd_HHmmss').json"
        $fullPath = Join-Path $Path $filename

        # Ensure directory exists
        $directory = Split-Path $fullPath -Parent
        if (-not (Test-Path $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }

        $Data | ConvertTo-Json -Depth 10 | Out-File -FilePath $fullPath -Encoding UTF8
        Write-Verbose "Data saved to: $fullPath"
        return $true
    }
    catch {
        Write-Warning "Failed to save to file share: $_"
        return $false
    }
}

function Send-ToWebhook {
    param(
        [string]$Url,
        [object]$Data,
        [hashtable]$Headers = @{}
    )

    try {
        $body = $Data | ConvertTo-Json -Depth 10 -Compress
        $response = Invoke-RestMethod -Uri $Url -Method Post -Body $body -ContentType "application/json" -Headers $Headers -ErrorAction Stop
        Write-Verbose "Data sent to webhook successfully"
        return $true
    }
    catch {
        Write-Warning "Failed to send to webhook: $_"
        return $false
    }
}

function Send-ToAzureBlob {
    param(
        [string]$StorageAccount,
        [string]$Container,
        [string]$SasToken,
        [object]$Data
    )

    try {
        $filename = "$($Data.ComputerName)_$(Get-Date -Format 'yyyyMMdd_HHmmss').json"
        $blobUrl = "https://$StorageAccount.blob.core.windows.net/$Container/$filename$SasToken"

        $body = $Data | ConvertTo-Json -Depth 10 -Compress
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($body)

        $headers = @{
            'x-ms-blob-type' = 'BlockBlob'
            'Content-Type' = 'application/json'
        }

        Invoke-RestMethod -Uri $blobUrl -Method Put -Headers $headers -Body $bytes -ErrorAction Stop
        Write-Verbose "Data uploaded to Azure Blob Storage successfully"
        return $true
    }
    catch {
        Write-Warning "Failed to upload to Azure Blob: $_"
        return $false
    }
}

#endregion

#region Main Script

try {
    Write-Verbose "Starting EDID data collection..."

    # Load configuration
    $config = $null
    if (Test-Path $ConfigPath) {
        $config = Get-Content $ConfigPath -Raw | ConvertFrom-Json
        Write-Verbose "Configuration loaded from: $ConfigPath"
    }
    else {
        Write-Warning "Configuration file not found at: $ConfigPath. Using output-only mode."
        $OutputOnly = $true
    }

    # Collect system context
    $computerName = $env:COMPUTERNAME
    $loggedInUser = try {
        (Get-WmiObject -Class Win32_ComputerSystem).UserName
    } catch {
        "SYSTEM"
    }
    $timestamp = Get-Date -Format "o"

    # Query monitor EDID data from WMI
    Write-Verbose "Querying WMI for monitor data..."
    $monitors = Get-WmiObject -Namespace root\wmi -Class WmiMonitorDescriptorMethods -ErrorAction Stop

    $monitorData = @()
    $monitorIndex = 0

    foreach ($monitor in $monitors) {
        $monitorIndex++
        Write-Verbose "Processing monitor $monitorIndex..."

        try {
            # Get EDID data
            $edidData = ($monitor.WmiGetMonitorRawEEdidV1Block(0)).BlockContent

            if ($edidData -and $edidData.Length -ge 128) {
                $monitorInfo = [PSCustomObject]@{
                    MonitorIndex = $monitorIndex
                    Manufacturer = Get-EDIDManufacturer -EDID $edidData
                    ProductCode = Get-EDIDProductCode -EDID $edidData
                    SerialNumber = Get-EDIDSerialNumber -EDID $edidData
                    ManufactureDate = Get-EDIDManufactureDate -EDID $edidData
                    DisplayName = Get-EDIDDisplayName -EDID $edidData
                    Resolution = Get-EDIDResolution -EDID $edidData
                    InstanceName = $monitor.InstanceName
                }

                $monitorData += $monitorInfo
                Write-Verbose "Monitor $monitorIndex processed: $($monitorInfo.Manufacturer) - $($monitorInfo.DisplayName)"
            }
        }
        catch {
            Write-Warning "Failed to process monitor $monitorIndex: $_"
        }
    }

    # Build complete data package
    $dataPackage = [PSCustomObject]@{
        ComputerName = $computerName
        LoggedInUser = $loggedInUser
        Timestamp = $timestamp
        MonitorCount = $monitorData.Count
        Monitors = $monitorData
        CollectorVersion = "1.0.0"
    }

    Write-Verbose "Collected data for $($monitorData.Count) monitor(s)"

    # Output to console if requested
    if ($OutputOnly -or $VerbosePreference -eq 'Continue') {
        Write-Output "=== EDID Data Collection ==="
        Write-Output $dataPackage | ConvertTo-Json -Depth 10
    }

    # Send data to configured endpoints
    if (-not $OutputOnly -and $config) {
        $successfulSend = $false

        # Try file share
        if ($config.FileShare -and $config.FileShare.Enabled) {
            Write-Verbose "Sending to file share..."
            if (Send-ToFileShare -Path $config.FileShare.Path -Data $dataPackage) {
                $successfulSend = $true
            }
        }

        # Try webhook
        if ($config.Webhook -and $config.Webhook.Enabled) {
            Write-Verbose "Sending to webhook..."
            $headers = @{}
            if ($config.Webhook.Headers) {
                $headers = $config.Webhook.Headers
            }
            if (Send-ToWebhook -Url $config.Webhook.Url -Data $dataPackage -Headers $headers) {
                $successfulSend = $true
            }
        }

        # Try Azure Blob
        if ($config.AzureBlob -and $config.AzureBlob.Enabled) {
            Write-Verbose "Sending to Azure Blob Storage..."
            if (Send-ToAzureBlob -StorageAccount $config.AzureBlob.StorageAccount -Container $config.AzureBlob.Container -SasToken $config.AzureBlob.SasToken -Data $dataPackage) {
                $successfulSend = $true
            }
        }

        if (-not $successfulSend) {
            Write-Warning "Failed to send data to any configured endpoint"
            exit 1
        }
    }

    Write-Verbose "EDID data collection completed successfully"
    exit 0
}
catch {
    Write-Error "EDID collection failed: $_"
    Write-Error $_.ScriptStackTrace
    exit 1
}

#endregion
