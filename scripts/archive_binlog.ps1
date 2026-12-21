# Konfigurasi MySQL
$mysqlBin = "C:\laragon\bin\mysql\mysql-8.0.30-winx64\bin"
$mysql = Join-Path $mysqlBin "mysql.exe"
$binlogDir = "C:\laragon\data\mysql-8"

# Folder arsip berdasarkan lokasi repository
$archiveDir = Join-Path $PSScriptRoot "..\backup-olist\binlog-archive"
New-Item -ItemType Directory -Force -Path $archiveDir | Out-Null
$archiveDir = (Resolve-Path $archiveDir).Path

# File log aktivitas
$logFile = Join-Path $archiveDir "archive.log"

try {
    # Membaca daftar binary log
    $logs = & $mysql -u root -N -e "SHOW BINARY LOGS;"

    if ($LASTEXITCODE -ne 0) {
        throw "Gagal membaca daftar binary log."
    }

    # Mengidentifikasi binary log yang masih aktif
    $activeLog = (& $mysql -u root -N -e "SHOW MASTER STATUS;" |
        Select-Object -First 1) -split "`t" | Select-Object -First 1

    if ($LASTEXITCODE -ne 0 -or !$activeLog) {
        throw "Gagal mengidentifikasi binary log aktif."
    }

    # Mengarsipkan binary log yang sudah tertutup
    foreach ($entry in $logs) {
        $fileName = ($entry -split "`t")[0]

        if ($fileName -eq $activeLog) {
            continue
        }

        $source = Join-Path $binlogDir $fileName
        $destination = Join-Path $archiveDir "$fileName-full"

        if (!(Test-Path $source)) {
            throw "File sumber tidak ditemukan: $fileName"
        }

        if (!(Test-Path $destination)) {
            Copy-Item $source $destination

            # Verifikasi integritas menggunakan SHA256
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
