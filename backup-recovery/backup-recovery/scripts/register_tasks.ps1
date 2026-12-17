<# Mendaftarkan tugas terjadwal (jalankan PowerShell sebagai Administrator sekali saja). #>
$full = Join-Path $PSScriptRoot "backup_full.ps1"
$arch = Join-Path $PSScriptRoot "archive_binlog.ps1"
$ps   = "powershell.exe"

# Full backup: Minggu 23:00
Register-ScheduledTask -TaskName "Olist Full Backup" -Force `
  -Action  (New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$full`"") `
  -Trigger (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At 23:00)

# Arsip binary log: setiap hari 23:30
Register-ScheduledTask -TaskName "Olist Binary Log Archive" -Force `
  -Action  (New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$arch`"") `
  -Trigger (New-ScheduledTaskTrigger -Daily -At 23:30)
