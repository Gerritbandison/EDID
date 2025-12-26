# Quick Start Guide - EDID Collector

Get up and running in 5 minutes!

## 📦 What You Need

- [ ] Windows devices to collect from (Win10/11, Server 2016+)
- [ ] A central location for data:
  - **File Share** (easiest): `\\server\share\EDIDData`
  - **Webhook**: Any HTTPS endpoint that accepts JSON POST
  - **Azure Blob**: Storage account + container + SAS token
- [ ] Deployment tool: NinjaOne, Intune, or manual

## 🚀 5-Minute Setup

### Step 1: Prepare Your Central Collection Point (2 min)

**Option A: File Share (Recommended)**
```powershell
# On your file server
New-Item -ItemType Directory -Path "C:\EDIDData" -Force
New-SmbShare -Name "EDIDData" -Path "C:\EDIDData" -FullAccess "Domain Computers"
```

**Option B: Azure Blob**
1. Create Storage Account → Containers → Create "edid-data"
2. Generate SAS token: Container → Shared access tokens → Generate
3. Copy SAS token (starts with `?sv=...`)

### Step 2: Configure Collection Endpoint (1 min)

Edit `config.json`:

**For File Share:**
```json
{
  "FileShare": {
    "Enabled": true,
    "Path": "\\\\YOURSERVER\\EDIDData"
  },
  "Webhook": {"Enabled": false},
  "AzureBlob": {"Enabled": false}
}
```

**For Azure Blob:**
```json
{
  "FileShare": {"Enabled": false},
  "Webhook": {"Enabled": false},
  "AzureBlob": {
    "Enabled": true,
    "StorageAccount": "yourstorageaccount",
    "Container": "edid-data",
    "SasToken": "?sv=2021-06-08&ss=b&srt=sco&sp=racwdli&se=..."
  }
}
```

### Step 3: Test on One Device (1 min)

```powershell
# Copy files to test machine
Copy-Item .\* -Destination C:\Temp\EDIDCollector -Recurse

# Install and test
cd C:\Temp\EDIDCollector
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\Install-EDIDCollector.ps1

# Run immediately to test
Start-ScheduledTask -TaskName "EDID Monitor Data Collection"

# Check results
Get-ScheduledTaskInfo -TaskName "EDID Monitor Data Collection"
```

### Step 4: Deploy to All Devices (1 min)

**NinjaOne:**
1. Scripting → New Script → Upload `Install-EDIDCollector.ps1`
2. Add `Get-MonitorEDID.ps1` and `config.json`
3. Create automation → Run on device group

**Intune:**
1. Devices → Scripts → Add
2. Upload `Install-EDIDCollector.ps1`
3. Run as System → Assign to devices

**Manual/GPO:**
- Copy to NETLOGON or SYSVOL
- Run via login script or GPO startup script

### Step 5: View Your Data!

Wait 24 hours for first collection, then:

```powershell
.\Export-EDIDData.ps1 -SourcePath "\\YOURSERVER\EDIDData" -ShowSummary
```

You'll see:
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
```

## 📊 Export Options

**CSV for Excel:**
```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -ExportFormat CSV
```

**HTML Report:**
```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -ExportFormat HTML
```

**Everything:**
```powershell
.\Export-EDIDData.ps1 -SourcePath "\\server\EDIDData" -ExportFormat All -ShowSummary
```

## 🔧 Common Issues

**"Access denied" on file share**
- Ensure computer accounts (not users) have write permission
- Task runs as SYSTEM

**No data collected**
```powershell
# Test manually with verbose output
cd C:\ProgramData\EDIDCollector
.\Get-MonitorEDID.ps1 -Verbose
```

**Scheduled task not running**
```powershell
# Check task status
Get-ScheduledTask -TaskName "EDID Monitor Data Collection"
Get-ScheduledTaskInfo -TaskName "EDID Monitor Data Collection"
```

## ✅ You're Done!

Data will now collect daily from all devices. Run the export script anytime to view current inventory.

**Next Steps:**
- Schedule weekly exports to CSV
- Create dashboard in Excel/PowerBI
- Set up alerting for new/removed monitors
- Track hardware refresh by manufacture date

---

Need help? See the full [README.md](README.md) for detailed documentation.
