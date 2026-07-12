#!/bin/bash

# set -e membuat script langsung berhenti (exit) jika ada perintah yang gagal/error
set -e

# Lokasi file log
LOG_FILE="monitoring.log"
# Endpoint yang dimonitor (default ke localhost jika tidak ada env variable)
TARGET_URL=${URL_TARGET:-"http://localhost:8000/health"}

echo "[$(date)] Memulai pengecekan kesehatan ke $TARGET_URL..." >> $LOG_FILE

# Menggunakan curl untuk cek health endpoint
# -s untuk silent, -f untuk fail jika HTTP status 400 ke atas
if curl -s -f "$TARGET_URL" > /dev/null; then
    echo "[$(date)] STATUS: OK - Aplikasi berjalan dengan baik." >> $LOG_FILE
else
    # Catatan: Karena menggunakan 'set -e', jika curl gagal, 
    # bagian ini sebenarnya tidak akan tereksekusi melainkan script langsung exit.
    # Ini adalah poin pembelajaran penting tentang perilaku 'set -e'!
    echo "[$(date)] STATUS: CRITICAL - Aplikasi tidak merespon!" >> $LOG_FILE
    exit 1
fi
