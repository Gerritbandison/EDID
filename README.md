# EDID Monitor Data Collection System

A complete enterprise solution for collecting, aggregating, and analyzing monitor EDID (Extended Display Identification Data) from all devices in your organization. Deploy via NinjaOne, Intune, or as a standalone scheduled task.

## 📋 Overview

This system automatically collects detailed information about all connected monitors across your device fleet, including:
- **Manufacturer** (Dell, Samsung, HP, etc.)
- **Product Code** and **Model Name**
- **Serial Number**
- **Manufacturing Date** (week and year)
- **Native Resolution**
- **Computer Name** and **Logged-in User**
- **Collection Timestamp**

Perfect for asset inventory, compliance tracking, hardware lifecycle management, and support operations.

## 🚀 Quick Start

### Option 1: File Share Collection (Recommended for Most)

1. **Set up a central file share:**
   ```powershell
   # On your file server
   New-Item -ItemType Directory -Path "C:\EDIDData" -Force
   New-SmbShare -Name "EDIDData" -Path "C:\EDIDData" -FullAccess "Domain Computers"
   ```

2. **Edit `config.json`:**
   ```json
   {
     "FileShare": {
       "Enabled": true,
       "Path": "\\\\yourserver\\EDIDData"
     }
   }
   ```

3. **Deploy to devices** (see deployment section below)

4. **Export and analyze data:**
   ```powershell
   .\Export-EDIDData.ps1 -SourcePath "\\yourserver\EDIDData" -ShowSummary
   ```

### Option 2: Webhook/API Collection

Perfect for cloud-native environments or custom integrations.

1. **Set up your webhook endpoint** (Azure Function, Logic App, or custom API)

2. **Edit `config.json`:**
   ```json
   {
     "Webhook": {
       "Enabled": true,
       "Url": "https://your-function.azurewebsites.net/api/edid",
       "Headers": {
         "x-functions-key": "your-api-key"
       }
     }
   }
   ```

### Option 3: Azure Blob Storage

1. **Create Azure Storage Account** and container

2. **Generate SAS token** with write permissions

3. **Edit `config.json`:**
   ```json
   {
     "AzureBlob": {
       "Enabled": true,
       "StorageAccount": "yourstorageaccount",
       "Container": "edid-data",
       "SasToken": "?sv=2021-06-08&ss=b&srt=sco&sp=w..."
     }
   }
   ```

## 📦 Components

| File | Purpose |
|------|---------|
| `Get-MonitorEDID.ps1` | Main collection script that gathers EDID data |
| `Install-EDIDCollector.ps1` | Automated installer that sets up scheduled task |
| `Export-EDIDData.ps1` | Aggregation tool that exports to CSV/HTML/JSON |
| `config.json` | Configuration file for collection endpoints |

## 🔧 Deployment Methods

### Method 1: NinjaOne (Recommended)

NinjaOne provides the best experience for centralized deployment and monitoring.

1. **Upload files to NinjaOne:**
   - Script Library → New → Upload `Get-MonitorEDID.ps1`
   - Upload `Install-EDIDCollector.ps1`
   - Create Script Variable for `config.json` content

2. **Create Automation Policy:**
   ```
   Name: Install EDID Collector
   Script: Install-EDIDCollector.ps1
   Parameters: -ConfigJson $env:EDID_CONFIG
   Run As: SYSTEM
   ```

3. **Deploy to device group:**
   - Select target devices/groups
   - Run automation policy
   - Monitor results in NinjaOne Activity Log

4. **Schedule regular collection:**
   - Create new automation
   - Script: Get-MonitorEDID.ps1
   - Schedule: Daily at 9:00 AM
   - Run As: SYSTEM

**Viewing Results in NinjaOne:**
- Activity → Automation Results
- Filter by script name
- View output for each device
- Export activity logs for analysis

### Method 2: Microsoft Intune

1. **Package scripts:**
   - Create a ZIP with all files
   - Or use Intune's PowerShell Scripts feature

2. **Deploy as PowerShell Script:**
   - Devices → Scripts → Add → Windows 10 and later
   - Upload `Install-EDIDCollector.ps1`
   - Run as: System
   - Assign to device groups

3. **Monitor deployment:**
   - Devices → Scripts → Select script
   - View deployment status
   - Check Monitor tab for results

4. **Optional: Proactive Remediation**
   - Create detection script that checks for installation
   - Remediation script runs installer if needed

### Method 3: Manual Installation

For testing or small deployments:

```powershell
# 1. Download files to C:\Temp\EDIDCollector

# 2. Edit config.json with your settings

# 3. Run installer
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
cd C:\Temp\EDIDCollector
.\Install-EDIDCollector.ps1

# 4. Test collection
Start-ScheduledTask -TaskName "EDID Monitor Data Collection"
```

### Method 4: Group Policy Deployment

1. **Create GPO:**
   - Computer Configuration → Policies → Windows Settings → Scripts
   - Startup Scripts → Add

2. **Copy files to SYSVOL:**
   ```
   \\domain.com\SYSVOL\domain.com\scripts\EDIDCollector\
   ```

3. **Configure script:**
   - Script Name: Install-EDIDCollector.ps1
   - Parameters: -ConfigJson (inline JSON or UNC path)

## 📊 Viewing and Analyzing Data

### Export to CSV

```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -ExportFormat CSV
```

Open the CSV in Excel for filtering and pivot tables.

### Generate HTML Report

```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -ExportFormat HTML -ShowSummary
```

Creates a beautiful HTML report with statistics and searchable tables.

### View Summary Statistics

```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -ShowSummary
```

Output:
```
═══════════════════════════════════════════════════════
Summary Statistics
═══════════════════════════════════════════════════════

Total Computers:           250
Total Monitors:            387
Avg Monitors per Computer: 1.55

Top Monitor Manufacturers:
  Dell                    152 monitors
  Samsung                  89 monitors
  HP                       67 monitors
  LG (Goldstar)           45 monitors
  ASUS                    34 monitors

Top Resolutions:
  1920x1080              198 monitors
  2560x1440               87 monitors
  3840x2160               45 monitors
  1920x1200               32 monitors
  1680x1050               25 monitors
```

### Deduplicate Data

If collecting frequently, remove duplicates to see latest state:

```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -DeduplicateMonitors -ExportFormat CSV
```

### Export Full JSON

For custom processing or importing into databases:

```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -ExportFormat JSON
```

## 🔍 Use Cases

### Asset Inventory
- Track all monitors across organization
- Identify aging hardware by manufacture date
- Plan refresh cycles based on model data

### Compliance & Auditing
- Verify monitor assignments
- Track hardware changes over time
- Generate compliance reports

### Support Operations
- Quickly identify user's monitor make/model
- Troubleshoot display issues with detailed specs
- Verify monitor capabilities (resolution, etc.)

### Lifecycle Management
- Identify monitors approaching end-of-life
- Track warranty periods by serial number
- Plan bulk replacements

## ⚙️ Configuration Options

### Collection Frequency

Change how often data is collected:

```powershell
# Daily (default)
.\Install-EDIDCollector.ps1 -CollectionFrequency Daily -ScheduleTime "09:00"

# Weekly (Mondays)
.\Install-EDIDCollector.ps1 -CollectionFrequency Weekly -ScheduleTime "08:00"

# Monthly
.\Install-EDIDCollector.ps1 -CollectionFrequency Monthly -ScheduleTime "07:00"
```

### Multiple Collection Endpoints

Enable multiple destinations simultaneously:

```json
{
  "FileShare": {
    "Enabled": true,
    "Path": "\\\\server\\share\\EDIDData"
  },
  "Webhook": {
    "Enabled": true,
    "Url": "https://your-api.com/edid"
  }
}
```

Data will be sent to ALL enabled endpoints.

### Custom Webhook Headers

Add authentication or custom headers:

```json
{
  "Webhook": {
    "Enabled": true,
    "Url": "https://your-api.com/edid",
    "Headers": {
      "Authorization": "Bearer eyJhbGciOiJIUzI1NiIs...",
      "X-API-Key": "your-api-key",
      "X-Client-ID": "edid-collector"
    }
  }
}
```

## 🛠️ Troubleshooting

### No data being collected

1. **Check scheduled task is running:**
   ```powershell
   Get-ScheduledTask -TaskName "EDID Monitor Data Collection"
   Get-ScheduledTaskInfo -TaskName "EDID Monitor Data Collection"
   ```

2. **Run manually with verbose output:**
   ```powershell
   cd C:\ProgramData\EDIDCollector
   .\Get-MonitorEDID.ps1 -Verbose
   ```

3. **Check WMI access:**
   ```powershell
   Get-WmiObject -Namespace root\wmi -Class WmiMonitorDescriptorMethods
   ```

### File share access denied

1. **Verify permissions:**
   ```powershell
   Test-Path "\\server\share\EDIDData"
   New-Item -ItemType File -Path "\\server\share\EDIDData\test.txt"
   ```

2. **Check computer account has write access** (task runs as SYSTEM)

3. **Verify network connectivity from scheduled task context**

### Webhook failing

1. **Test webhook manually:**
   ```powershell
   $testData = @{Test="Data"} | ConvertTo-Json
   Invoke-RestMethod -Uri "YOUR_WEBHOOK_URL" -Method Post -Body $testData -ContentType "application/json"
   ```

2. **Check webhook logs** for errors

3. **Verify HTTPS certificate is valid**

### Missing monitor data

Some monitors may not expose full EDID data. This is normal for:
- Built-in laptop displays (sometimes)
- Very old monitors
- USB display adapters
- Virtual displays

### Installation fails

Run with elevated permissions:
```powershell
# Right-click PowerShell → Run as Administrator
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\Install-EDIDCollector.ps1 -Verbose
```

## 🔐 Security Considerations

### Data Privacy
- EDID data is **hardware information** (not personal data)
- However, it's tied to computer name and username
- Follow your organization's data retention policies

### Network Security
- Use **UNC paths with authentication** for file shares
- Use **HTTPS** for webhooks
- Use **SAS tokens** (not storage keys) for Azure Blob
- Rotate credentials periodically

### Execution Policy
- Scripts run as SYSTEM (no user interaction)
- Signed scripts recommended for production
- Use AppLocker/WDAC if required

## 📝 Uninstalling

```powershell
.\Install-EDIDCollector.ps1 -Uninstall
```

This removes:
- Scheduled task
- Installation directory (C:\ProgramData\EDIDCollector)
- All local files

Collected data on file share/cloud is preserved.

## 🔄 Updates and Maintenance

### Updating the Collector

1. **Download new version of scripts**
2. **Re-run installer** (preserves existing config)
   ```powershell
   .\Install-EDIDCollector.ps1
   ```

### Changing Configuration

1. **Edit config file:**
   ```powershell
   notepad C:\ProgramData\EDIDCollector\config.json
   ```

2. **No reinstall needed** - changes take effect on next run

### Monitoring Collection Health

Create a monitoring script to verify data is being collected:

```powershell
$latestFile = Get-ChildItem "\\server\share\EDIDData" -Filter "*.json" |
              Sort-Object LastWriteTime -Descending |
              Select-Object -First 1

$hoursOld = ((Get-Date) - $latestFile.LastWriteTime).TotalHours

if ($hoursOld -gt 48) {
    Write-Warning "No data collected in $hoursOld hours!"
}
```

## 📞 Support and Contributing

### Getting Help
- Check the troubleshooting section above
- Review logs in Event Viewer (Application log)
- Test with `-Verbose` flag for detailed output

### Sample Webhook Endpoint (Azure Function)

```csharp
using Microsoft.AspNetCore.Mvc;
using Microsoft.Azure.WebJobs;
using Microsoft.Azure.WebJobs.Extensions.Http;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;
using System.IO;
using System.Threading.Tasks;

public static class EDIDCollector
{
    [FunctionName("CollectEDID")]
    public static async Task<IActionResult> Run(
        [HttpTrigger(AuthorizationLevel.Function, "post")] HttpRequest req,
        [Blob("edid-data/{rand-guid}.json", FileAccess.Write)] Stream outputBlob,
        ILogger log)
    {
        string requestBody = await new StreamReader(req.Body).ReadToEndAsync();
        await outputBlob.WriteAsync(System.Text.Encoding.UTF8.GetBytes(requestBody));

        log.LogInformation($"EDID data collected");
        return new OkResult();
    }
}
```

## 📄 License

This project is provided as-is for enterprise use. Modify as needed for your environment.

## 🎯 Roadmap

Potential future enhancements:
- PowerBI dashboard template
- Automated warranty lookup by serial number
- Monitor health scoring
- Change detection and alerting
- Integration with ServiceNow/CMDB
- Support for macOS and Linux

---

**Version:** 1.0.0
**Last Updated:** 2024-12-26
**Minimum Requirements:** Windows 10/Server 2016, PowerShell 5.1
