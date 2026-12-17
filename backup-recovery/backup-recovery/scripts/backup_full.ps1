<#
 Full backup olist_sbd dengan mysqldump, lengkap dengan pencatatan ukuran, durasi,
 dan rotasi (hapus backup lebih tua dari -KeepDays hari).
 Kata sandi MySQL (jika ada) diambil dari variabel lingkungan MYSQL_PWD, tidak ditulis di kode.
 Contoh: powershell -NoProfile -ExecutionPolicy Bypass -File scripts\backup_full.ps1
#>
param(
  [string]$MysqlBin  = "C:\laragon\bin\mysql\mysql-8.0.30-winx64\bin",
  [string]$Database  = "olist_sbd",
  [string]$User      = "root",
  [string]$BackupDir = (Join-Path $PSScriptRoot "..\backup-olist"),
  [int]$KeepDays     = 28
)
$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
$logFile = Join-Path $BackupDir "backup_full.log"
$stamp   = Get-Date -Format "yyyyMMdd_HHmm"
$outFile = Join-Path $BackupDir "${Database}_full_$stamp.sql"

try {
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  # --source-data=2 menulis posisi binary log ke komentar dump (titik awal PITR)
  & (Join-Path $MysqlBin "mysqldump.exe") -u $User `
      --single-transaction --routines --triggers --source-data=2 `
      --result-file="$outFile" $Database
  if ($LASTEXITCODE -ne 0) { throw "mysqldump gagal (exit code $LASTEXITCODE)" }
  $sw.Stop()

  $size = (Get-Item $outFile).Length
  $msg = "[{0}] OK {1} ukuran={2} byte durasi={3:N2} detik" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $outFile, $size, $sw.Elapsed.TotalSeconds
  Add-Content $logFile $msg
  Write-Host $msg

  # Rotasi sederhana: hapus full backup yang lebih tua dari $KeepDays hari
  Get-ChildItem $BackupDir -Filter "${Database}_full_*.sql" |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$KeepDays) } |
    ForEach-Object {
      Remove-Item $_.FullName -Force
      Add-Content $logFile ("[{0}] Rotasi: hapus {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $_.Name)
    }
}
catch {
  Add-Content $logFile ("[{0}] GAGAL: {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $_)
  throw
}
