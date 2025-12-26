<#
.SYNOPSIS
    Aggregates and exports EDID data collected from all devices.

.DESCRIPTION
    Reads JSON files from the central collection location (file share or Azure Blob),
    aggregates the data, and exports to various formats (CSV, HTML report, JSON summary).
    Provides statistics and insights on monitor inventory across your device fleet.

.PARAMETER SourcePath
    Path to the directory containing collected JSON files (file share or local path)

.PARAMETER OutputPath
    Directory where export files will be saved. Defaults to current directory.

.PARAMETER ExportFormat
    Output format(s). Options: CSV, HTML, JSON, All. Defaults to All.

.PARAMETER ShowSummary
    Display summary statistics in the console

.PARAMETER GroupByComputer
    Create separate reports for each computer

.PARAMETER DeduplicateMonitors
    Remove duplicate monitor entries (same serial number from same computer)

.EXAMPLE
    .\Export-EDIDData.ps1 -SourcePath "\\server\share\EDIDData" -ShowSummary

.EXAMPLE
    .\Export-EDIDData.ps1 -SourcePath "C:\EDIDData" -ExportFormat CSV -OutputPath "C:\Reports"

.EXAMPLE
    .\Export-EDIDData.ps1 -SourcePath "\\server\share\EDIDData" -DeduplicateMonitors -ExportFormat All
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$SourcePath,

    [Parameter(Mandatory=$false)]
    [string]$OutputPath = ".",

    [Parameter(Mandatory=$false)]
    [ValidateSet("CSV", "HTML", "JSON", "All")]
    [string]$ExportFormat = "All",

    [Parameter(Mandatory=$false)]
    [switch]$ShowSummary,

    [Parameter(Mandatory=$false)]
    [switch]$GroupByComputer,

    [Parameter(Mandatory=$false)]
    [switch]$DeduplicateMonitors
)

$ErrorActionPreference = "Stop"

Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "EDID Data Export and Analysis Tool" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Verify source path exists
if (-not (Test-Path $SourcePath)) {
    Write-Error "Source path not found: $SourcePath"
    exit 1
}

# Ensure output directory exists
if (-not (Test-Path $OutputPath)) {
    New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
}

# Collect all JSON files
Write-Host "[1/4] Collecting data files..." -ForegroundColor Yellow
$jsonFiles = Get-ChildItem -Path $SourcePath -Filter "*.json" -Recurse
Write-Host "  Found $($jsonFiles.Count) data file(s)" -ForegroundColor Green

if ($jsonFiles.Count -eq 0) {
    Write-Warning "No JSON files found in $SourcePath"
    exit 0
}

# Parse and aggregate data
Write-Host "[2/4] Parsing and aggregating data..." -ForegroundColor Yellow
$allData = @()
$parseErrors = 0

foreach ($file in $jsonFiles) {
    try {
        $data = Get-Content $file.FullName -Raw | ConvertFrom-Json
        $allData += $data
    }
    catch {
        $parseErrors++
        Write-Warning "Failed to parse $($file.Name): $_"
    }
}

Write-Host "  Parsed $($allData.Count) record(s) successfully" -ForegroundColor Green
if ($parseErrors -gt 0) {
    Write-Host "  ⚠ $parseErrors file(s) had parse errors" -ForegroundColor Yellow
}

# Build flattened monitor list
$monitorList = @()
foreach ($record in $allData) {
    foreach ($monitor in $record.Monitors) {
        $monitorList += [PSCustomObject]@{
            ComputerName = $record.ComputerName
            LoggedInUser = $record.LoggedInUser
            CollectionDate = $record.Timestamp
            MonitorIndex = $monitor.MonitorIndex
            Manufacturer = $monitor.Manufacturer
            ManufacturerName = Get-ManufacturerName $monitor.Manufacturer
            ProductCode = $monitor.ProductCode
            DisplayName = $monitor.DisplayName
            SerialNumber = $monitor.SerialNumber
            ManufactureDate = $monitor.ManufactureDate
            Resolution = $monitor.Resolution
            InstanceName = $monitor.InstanceName
        }
    }
}

Write-Host "  Total monitors found: $($monitorList.Count)" -ForegroundColor Green

# Deduplicate if requested
if ($DeduplicateMonitors) {
    Write-Host "[3/4] Deduplicating monitor entries..." -ForegroundColor Yellow
    $originalCount = $monitorList.Count

    # Group by computer and serial number, take the most recent
    $monitorList = $monitorList |
        Group-Object ComputerName, SerialNumber |
        ForEach-Object {
            $_.Group | Sort-Object CollectionDate -Descending | Select-Object -First 1
        }

    $dedupedCount = $monitorList.Count
    $removed = $originalCount - $dedupedCount
    Write-Host "  Removed $removed duplicate(s), $dedupedCount unique monitor(s) remaining" -ForegroundColor Green
}
else {
    Write-Host "[3/4] Skipping deduplication" -ForegroundColor Yellow
}

# Generate exports
Write-Host "[4/4] Generating export files..." -ForegroundColor Yellow
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

# Export to CSV
if ($ExportFormat -eq "CSV" -or $ExportFormat -eq "All") {
    $csvPath = Join-Path $OutputPath "EDID_Export_$timestamp.csv"
    $monitorList | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8
    Write-Host "  ✓ CSV exported: $csvPath" -ForegroundColor Green
}

# Export to JSON
if ($ExportFormat -eq "JSON" -or $ExportFormat -eq "All") {
    $jsonPath = Join-Path $OutputPath "EDID_Export_$timestamp.json"
    $exportData = @{
        ExportDate = Get-Date -Format "o"
        TotalComputers = ($monitorList | Select-Object -Unique ComputerName).Count
        TotalMonitors = $monitorList.Count
        Data = $monitorList
    }
    $exportData | ConvertTo-Json -Depth 10 | Out-File -FilePath $jsonPath -Encoding UTF8
    Write-Host "  ✓ JSON exported: $jsonPath" -ForegroundColor Green
}

# Export to HTML
if ($ExportFormat -eq "HTML" -or $ExportFormat -eq "All") {
    $htmlPath = Join-Path $OutputPath "EDID_Report_$timestamp.html"
    $html = Generate-HTMLReport -MonitorData $monitorList
    $html | Out-File -FilePath $htmlPath -Encoding UTF8
    Write-Host "  ✓ HTML report: $htmlPath" -ForegroundColor Green
}

# Display summary statistics
if ($ShowSummary -or $ExportFormat -eq "All") {
    Write-Host ""
    Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host "Summary Statistics" -ForegroundColor Cyan
    Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host ""

    $totalComputers = ($monitorList | Select-Object -Unique ComputerName).Count
    $totalMonitors = $monitorList.Count
    $avgMonitorsPerComputer = [math]::Round($totalMonitors / $totalComputers, 2)

    Write-Host "Total Computers:           $totalComputers"
    Write-Host "Total Monitors:            $totalMonitors"
    Write-Host "Avg Monitors per Computer: $avgMonitorsPerComputer"
    Write-Host ""

    Write-Host "Top Monitor Manufacturers:" -ForegroundColor Yellow
    $monitorList |
        Group-Object ManufacturerName |
        Sort-Object Count -Descending |
        Select-Object -First 10 |
        ForEach-Object {
            Write-Host ("  {0,-20} {1,5} monitors" -f $_.Name, $_.Count)
        }
    Write-Host ""

    Write-Host "Top Resolutions:" -ForegroundColor Yellow
    $monitorList |
        Where-Object { $_.Resolution } |
        Group-Object Resolution |
        Sort-Object Count -Descending |
        Select-Object -First 5 |
        ForEach-Object {
            Write-Host ("  {0,-15} {1,5} monitors" -f $_.Name, $_.Count)
        }
    Write-Host ""

    Write-Host "Computers with Multiple Monitors:" -ForegroundColor Yellow
    $multiMonitor = $monitorList |
        Group-Object ComputerName |
        Where-Object { $_.Count -gt 1 } |
        Sort-Object Count -Descending

    Write-Host "  $($multiMonitor.Count) computer(s) have multiple monitors"
    $multiMonitor | Select-Object -First 10 | ForEach-Object {
        Write-Host ("  {0,-20} {1,2} monitors" -f $_.Name, $_.Count)
    }
    Write-Host ""
}

Write-Host "Export complete!" -ForegroundColor Green
Write-Host ""

#region Helper Functions

function Get-ManufacturerName {
    param([string]$Code)

    $manufacturers = @{
        "DEL" = "Dell"
        "SAM" = "Samsung"
        "HWP" = "HP"
        "ACR" = "Acer"
        "ACI" = "ASUS"
        "BNQ" = "BenQ"
        "LEN" = "Lenovo"
        "AOC" = "AOC"
        "VSC" = "ViewSonic"
        "PHL" = "Philips"
        "GSM" = "LG (Goldstar)"
        "IVM" = "Iiyama"
        "ENC" = "Eizo"
        "NEC" = "NEC"
        "SNY" = "Sony"
        "MEI" = "Panasonic"
        "APP" = "Apple"
        "MSI" = "MSI"
        "VIZ" = "Vizio"
        "HPN" = "HP (Alt)"
        "CPL" = "Compal"
        "CMN" = "Chi Mei (Innolux)"
        "LGD" = "LG Display"
        "BOE" = "BOE Technology"
        "SHP" = "Sharp"
        "AUO" = "AU Optronics"
        "SEC" = "Samsung (SEC)"
        "SDC" = "Samsung Display"
        "LPL" = "LG Philips"
    }

    if ($manufacturers.ContainsKey($Code)) {
        return $manufacturers[$Code]
    }
    return $Code
}

function Generate-HTMLReport {
    param([array]$MonitorData)

    $totalComputers = ($MonitorData | Select-Object -Unique ComputerName).Count
    $totalMonitors = $MonitorData.Count

    # Build table rows
    $tableRows = ""
    foreach ($monitor in $MonitorData | Sort-Object ComputerName, MonitorIndex) {
        $tableRows += @"
        <tr>
            <td>$($monitor.ComputerName)</td>
            <td>$($monitor.LoggedInUser)</td>
            <td>$($monitor.MonitorIndex)</td>
            <td>$($monitor.ManufacturerName)</td>
            <td>$($monitor.DisplayName)</td>
            <td>$($monitor.SerialNumber)</td>
            <td>$($monitor.Resolution)</td>
            <td>$($monitor.ManufactureDate)</td>
            <td>$($monitor.CollectionDate)</td>
        </tr>
"@
    }

    $html = @"
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>EDID Monitor Inventory Report</title>
    <style>
        body {
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            margin: 20px;
            background-color: #f5f5f5;
        }
        .container {
            max-width: 1400px;
            margin: 0 auto;
            background-color: white;
            padding: 30px;
            border-radius: 8px;
            box-shadow: 0 2px 4px rgba(0,0,0,0.1);
        }
        h1 {
            color: #333;
            border-bottom: 3px solid #0078d4;
            padding-bottom: 10px;
        }
        .stats {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
            gap: 20px;
            margin: 20px 0;
        }
        .stat-box {
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            padding: 20px;
            border-radius: 8px;
            text-align: center;
        }
        .stat-box h3 {
            margin: 0 0 10px 0;
            font-size: 14px;
            opacity: 0.9;
        }
        .stat-box .number {
            font-size: 32px;
            font-weight: bold;
        }
        table {
            width: 100%;
            border-collapse: collapse;
            margin-top: 20px;
        }
        th {
            background-color: #0078d4;
            color: white;
            padding: 12px;
            text-align: left;
            font-weight: 600;
            position: sticky;
            top: 0;
        }
        td {
            padding: 10px 12px;
            border-bottom: 1px solid #ddd;
        }
        tr:hover {
            background-color: #f5f5f5;
        }
        tr:nth-child(even) {
            background-color: #fafafa;
        }
        .timestamp {
            color: #666;
            font-size: 14px;
            margin-top: 20px;
        }
    </style>
</head>
<body>
    <div class="container">
        <h1>📊 EDID Monitor Inventory Report</h1>

        <div class="stats">
            <div class="stat-box">
                <h3>Total Computers</h3>
                <div class="number">$totalComputers</div>
            </div>
            <div class="stat-box">
                <h3>Total Monitors</h3>
                <div class="number">$totalMonitors</div>
            </div>
            <div class="stat-box">
                <h3>Avg per Computer</h3>
                <div class="number">$([math]::Round($totalMonitors / $totalComputers, 1))</div>
            </div>
        </div>

        <table>
            <thead>
                <tr>
                    <th>Computer</th>
                    <th>User</th>
                    <th>#</th>
                    <th>Manufacturer</th>
                    <th>Display Name</th>
                    <th>Serial Number</th>
                    <th>Resolution</th>
                    <th>Manufacture Date</th>
                    <th>Collected</th>
                </tr>
            </thead>
            <tbody>
                $tableRows
            </tbody>
        </table>

        <div class="timestamp">
            Report generated: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        </div>
    </div>
</body>
</html>
"@

    return $html
}

#endregion
