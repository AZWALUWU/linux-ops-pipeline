# Laporan Insiden & Diagnosa: Container Crash Jam 3 Pagi

## Kronologi Insiden
Aplikasi monitoring mendeteksi bahwa container `my-ops-app` tiba-tiba mati karena indikasi awal berupa memory leak (simulasi).

## Langkah Diagnosa & Troubleshooting
Untuk mengetahui penyebab container mati, langkah-langkah berikut dilakukan langsung dari terminal Linux:

1. **Melihat 50 Log Terakhir Container**
   Digunakan untuk melihat pesan error terakhir sebelum aplikasi crash:
   ```bash
   docker logs --tail 50 my-ops-app
