# Azure Function (PowerShell) webhook for EDID data collection
#
# Setup Instructions:
# 1. Create Azure Function App with PowerShell runtime
# 2. Create HTTP trigger function
# 3. Copy this code to run.ps1
# 4. Configure function.json for blob output binding
# 5. Set function key for authentication
#
# URL format: https://yourapp.azurewebsites.net/api/CollectEDID?code=YOUR_KEY

using namespace System.Net

param($Request, $TriggerMetadata)

$StatusCode = [HttpStatusCode]::OK
$Body = @{}

try {
    Write-Host "EDID data collection request received"

    # Parse request body
    $EDIDData = $Request.Body

    # Validate required fields
    if (-not $EDIDData.ComputerName -or -not $EDIDData.Monitors) {
        Write-Warning "Invalid data structure received"
        $StatusCode = [HttpStatusCode]::BadRequest
        $Body = @{
            status = "error"
            message = "Missing required fields (ComputerName, Monitors)"
        }
    }
    else {
        $computerName = $EDIDData.ComputerName
        $monitorCount = $EDIDData.Monitors.Count
        $timestamp = $EDIDData.Timestamp

        Write-Host "Processing EDID data from $computerName ($monitorCount monitor(s))"

        # Generate filename
        $filename = "$($computerName)_$(Get-Date -Format 'yyyyMMdd_HHmmss').json"

        # Save to blob storage (using output binding)
        $outputPath = "edid-data/$filename"
        Push-OutputBinding -Name outputBlob -Value ($EDIDData | ConvertTo-Json -Depth 10)

        Write-Host "EDID data saved to $outputPath"

        # Optional: Send notifications for specific scenarios
        if ($monitorCount -eq 0) {
            Write-Warning "No monitors detected on $computerName"
            # Could send alert here
        }

        if ($monitorCount -gt 3) {
            Write-Host "Multi-monitor setup detected: $monitorCount monitors"
        }

        # Optional: Update Azure Table Storage for quick queries
        # $tableEntity = @{
        #     PartitionKey = $computerName
        #     RowKey = (Get-Date).ToString("yyyyMMddHHmmss")
        #     ComputerName = $computerName
        #     MonitorCount = $monitorCount
        #     Timestamp = $timestamp
        # }
        # Push-OutputBinding -Name tableOutput -Value $tableEntity

        $Body = @{
            status = "success"
            message = "Data received from $computerName"
            monitorCount = $monitorCount
            timestamp = (Get-Date -Format "o")
        }
    }
}
catch {
    Write-Error "Error processing EDID data: $_"
    $StatusCode = [HttpStatusCode]::InternalServerError
    $Body = @{
        status = "error"
        message = "Internal server error"
    }
}

# Return response
Push-OutputBinding -Name Response -Value ([HttpResponseContext]@{
    StatusCode = $StatusCode
    Body = ($Body | ConvertTo-Json)
    Headers = @{
        "Content-Type" = "application/json"
    }
})
