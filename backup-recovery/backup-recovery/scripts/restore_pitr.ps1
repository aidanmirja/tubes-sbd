<#
 Restore full backup ke database uji, ukur durasi (RTO), lalu (opsional) PITR dengan mysqlbinlog.
 Contoh restore saja:
   .\restore_pitr.ps1 -Dump ..\backup-olist\olist_recovery_test_baseline.sql
 Contoh restore + PITR:
   .\restore_pitr.ps1 -Dump ..\backup-olist\olist_sbd_pitr_base.sql `
       -Binlog C:\laragon\data\mysql-8\mysql-bin.000001 -StartPosition <posisi dari komentar dump> -StopPosition <posisi sebelum DELETE>
#>
param(
  [Parameter(Mandatory)][string]$Dump,
  [string]$Database = "olist_recovery_test",
  [string]$MysqlBin = "C:\laragon\bin\mysql\mysql-8.0.30-winx64\bin",
  [string]$User     = "root",
  [string]$Binlog,
  [long]$StartPosition,
  [long]$StopPosition,
  [string]$StopDatetime
)
$ErrorActionPreference = "Stop"
$mysql = Join-Path $MysqlBin "mysql.exe"
$mysqlbinlog = Join-Path $MysqlBin "mysqlbinlog.exe"

$sw = [System.Diagnostics.Stopwatch]::StartNew()
& $mysql -u $User -e "DROP DATABASE IF EXISTS $Database; CREATE DATABASE $Database;"
cmd /c "`"$mysql`" -u $User $Database < `"$Dump`""
if ($LASTEXITCODE -ne 0) { throw "Import dump gagal." }
$sw.Stop()
Write-Host ("Durasi restore: {0:N2} detik" -f $sw.Elapsed.TotalSeconds)

if ($Binlog) {
  $blArgs = "--database=$Database"
  if ($StartPosition)  { $blArgs += " --start-position=$StartPosition" }
  if ($StopPosition)   { $blArgs += " --stop-position=$StopPosition" }
  if ($StopDatetime)   { $blArgs += " --stop-datetime=`"$StopDatetime`"" }
  cmd /c "`"$mysqlbinlog`" $blArgs `"$Binlog`" | `"$mysql`" -u $User $Database"
  if ($LASTEXITCODE -ne 0) { throw "Replay binary log gagal." }
  Write-Host "PITR selesai."
}

& $mysql -u $User -D $Database -e "SELECT COUNT(*) AS jumlah_orders FROM orders; CHECKSUM TABLE orders;"
