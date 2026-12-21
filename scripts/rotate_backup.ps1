
$backupDir = Join-Path $PSScriptRoot "..\backup-olist" | Resolve-Path
$retentionDays = 28
$cutoffDate = (Get-Date).AddDays(-$retentionDays)
$logFile = Join-Path $backupDir "rotation.log"

# Folder arsip binlog
$archiveDir = Join-Path $backupDir "binlog-archive"

# Hapus backup SQL yang lebih lama dari 28 hari
Get-ChildItem -Path $backupDir -File -Filter "*.sql" |
    Where-Object { $_.LastWriteTime -lt $cutoffDate } |
    ForEach-Object {
        Add-Content $logFile "[$(Get-Date)] Menghapus $($_.Name)"
        Remove-Item $_.FullName -Force
    }

# Hapus arsip binlog yang lebih lama dari 28 hari
if (Test-Path $archiveDir) {
    Get-ChildItem -Path $archiveDir -File -Filter "mysql-bin.*" |
        Where-Object { $_.LastWriteTime -lt $cutoffDate } |
        ForEach-Object {
            Add-Content $logFile "[$(Get-Date)] Menghapus $($_.Name)"
            Remove-Item $_.FullName -Force
        }
}

Add-Content $logFile "[$(Get-Date)] Rotasi backup selesai."
