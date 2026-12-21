
$mysqlBin = "C:\laragon\bin\mysql\mysql-8.0.30-winx64\bin"
$mysql = Join-Path $mysqlBin "mysql.exe"
$binlogDir = "C:\laragon\data\mysql-8"
$archiveDir = "C:\Users\Hikam Putera\Documents\GitHub\tubes-sbd\backup-olist\binlog-archive"

$logFile = Join-Path $archiveDir "archive.log"

New-Item -ItemType Directory -Force -Path $archiveDir | Out-Null

try {
    # Tutup binary log aktif dan buat file baru
    & $mysql -u root -e "FLUSH BINARY LOGS;"

    if ($LASTEXITCODE -ne 0) {
        throw "Gagal melakukan rotasi binary log."
    }

    # Baca daftar binary log
    $logs = & $mysql -u root -N -e "SHOW BINARY LOGS;"

    if ($LASTEXITCODE -ne 0) {
        throw "Gagal membaca daftar binary log."
    }

    # Arsipkan semua file selain yang sedang aktif
    $archiveLogs = @($logs | Select-Object -SkipLast 1)

    foreach ($entry in $archiveLogs) {
        $fileName = ($entry -split "`t")[0]
        $source = Join-Path $binlogDir $fileName
        $destination = Join-Path $archiveDir "$fileName-full"

        if (!(Test-Path $source)) {
            throw "File sumber tidak ditemukan: $fileName"
        }

        if (!(Test-Path $destination)) {
            Copy-Item $source $destination

            $sourceHash = (Get-FileHash $source -Algorithm SHA256).Hash
            $destinationHash = (Get-FileHash $destination -Algorithm SHA256).Hash

            if ($sourceHash -ne $destinationHash) {
                throw "Verifikasi SHA256 gagal: $fileName"
            }

            Add-Content $logFile "[$(Get-Date)] Berhasil mengarsipkan $fileName"
        }
    }

    Add-Content $logFile "[$(Get-Date)] Proses arsip selesai."
}
catch {
    Add-Content $logFile "[$(Get-Date)] ERROR: $_"
    throw
}
