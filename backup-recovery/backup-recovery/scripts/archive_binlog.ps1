<#
 Arsip binary log (incremental backup) + rotasi.
 Menyalin semua binlog KECUALI yang terakhir (masih aktif ditulis) ke folder arsip,
 lalu menghapus arsip yang lebih tua dari -KeepDays hari.
#>
param(
  [string]$MysqlBin   = "C:\laragon\bin\mysql\mysql-8.0.30-winx64\bin",
  [string]$BinlogDir  = "C:\laragon\data\mysql-8",
  [string]$ArchiveDir = (Join-Path $PSScriptRoot "..\backup-olist\binlog-archive"),
  [string]$User       = "root",
  [int]$KeepDays      = 28
)
$ErrorActionPreference = "Stop"
$mysql   = Join-Path $MysqlBin "mysql.exe"
$logFile = Join-Path $ArchiveDir "archive.log"
New-Item -ItemType Directory -Force -Path $ArchiveDir | Out-Null

try {
  $logs = & $mysql -u $User -N -e "SHOW BINARY LOGS;"
  if ($LASTEXITCODE -ne 0) { throw "Gagal membaca daftar binary log." }

  $archiveLogs = @($logs | Select-Object -SkipLast 1)
  foreach ($entry in $archiveLogs) {
    $fileName    = ($entry -split "`t")[0]
    $source      = Join-Path $BinlogDir $fileName
    $destination = Join-Path $ArchiveDir $fileName
    if (-not (Test-Path $destination)) {
      Copy-Item -Path $source -Destination $destination
    }
  }

  # Rotasi sederhana
  Get-ChildItem $ArchiveDir -Filter "mysql-bin.*" |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$KeepDays) } |
    Remove-Item -Force

  Add-Content $logFile ("[{0}] Proses arsip selesai." -f (Get-Date -Format "MM/dd/yyyy HH:mm:ss"))
}
catch {
  Add-Content $logFile ("[{0}] GAGAL: {1}" -f (Get-Date -Format "MM/dd/yyyy HH:mm:ss"), $_)
  throw
}
