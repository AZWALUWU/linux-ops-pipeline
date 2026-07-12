# Linux Ops Pipeline: Dari Nol ke Container

Repository ini berisi proyek monitoring service sederhana yang berjalan di dalam Docker container, dilengkapi dengan automated pipeline menggunakan GitHub Actions, serta skrip otomatisasi pemulihan (*self-healing script*).

## 🚀 Fitur Utama
- **Multi-stage Build Dockerfile**: Menghasilkan image aplikasi Python super ramping (~20 MB) menggunakan base image Alpine.
- **Automated Monitoring**: Skrip Bash dengan error handling (`set -e`) untuk memantau status kesehatan endpoint secara berkala.
- **Self-Healing Mechanism**: Skrip recovery otomatis yang mendeteksi container crash dan menyalakannya kembali dalam hitungan detik.
- **CI/CD Pipeline**: GitHub Actions otomatis mendeteksi perubahan, melakukan linting, dan mem-push image baru ke GitHub Container Registry (GHCR).

## 📁 Struktur Folder
- `.github/workflows/`: Konfigurasi CI/CD GitHub Actions.
- `src/`: Source code aplikasi Python (Health endpoint).
- `scripts/`: Skrip otomasi Bash (`monitor.sh` dan `recovery.sh`).
- `Dockerfile`: Spesifikasi containerization aplikasi.
- `SCENARIO.md`: Dokumentasi penanganan insiden container crash.

## 🛠️ Cara Menjalankan Secara Lokal

1. **Build & Run Container:**
   ```bash
   docker build -t linux-ops-app:latest .
   docker run -d -p 8080:8000 --name my-ops-app linux-ops-app:latest
Jalankan Monitoring:

Bash
URL_TARGET="http://localhost:8080/health" ./scripts/monitor.sh
Uji Coba Auto-Recovery:

Bash
docker stop my-ops-app
./scripts/recovery.sh
*Simpan dengan `Ctrl + O`, `Enter`, lalu keluar dengan `Ctrl + X`.*

---

### 2. Push Semua Progres Akhir ke GitHub
Sekarang, mari kita masukkan semua file baru (`recovery.sh`, `SCENARIO.md`, dan `README.md` yang baru) ke dalam GitHub repository kamu:

```bash
git add .
git commit -m "docs: complete final documentation and recovery scripts"
git push origin main
