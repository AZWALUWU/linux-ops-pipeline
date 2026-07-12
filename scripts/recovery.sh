#!/bin/bash

CONTAINER_NAME="my-ops-app"

echo "[$(date)] Mengecek status container: $CONTAINER_NAME..."

# Cek apakah container sedang berjalan (running)
if [ "$(docker inspect -f '{{.State.Running}}' $CONTAINER_NAME 2>/dev/null)" == "true" ]; then
    echo "[$(date)] STATUS: Aman. Container $CONTAINER_NAME sedang berjalan."
else
    echo "[$(date)] WARNING: Container $CONTAINER_NAME MATI atau CRASH!"
    echo "[$(date)] Mencoba me-restart container secara otomatis..."
    
    # Perintah untuk menghidupkan kembali container yang mati
    docker start $CONTAINER_NAME
    
    # Verifikasi ulang setelah di-restart
    if [ "$(docker inspect -f '{{.State.Running}}' $CONTAINER_NAME 2>/dev/null)" == "true" ]; then
        echo "[$(date)] SUCCESS: Container $CONTAINER_NAME berhasil di-recovery dan aktif kembali."
    else
        echo "[$(date)] ERROR: Gagal me-restart container. Butuh pengecekan manual!"
        exit 1
    fi
fi
