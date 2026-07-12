# Stage 1: Builder Stage (untuk menyalin dan menyiapkan aplikasi)
FROM python:3.11-alpine AS builder
WORKDIR /app
COPY src/ /app/src/

# Stage 2: Final Stage (Image akhir yang akan dijalankan di production)
FROM python:3.11-alpine
WORKDIR /app

# Hanya menyalin file yang dibutuhkan dari stage builder untuk memperkecil ukuran image
COPY --from=builder /app/src /app/src

# Set Environment Variable default sesuai instruksi tugas
ENV PORT=8000

# Membuka port 8000 di dalam container
EXPOSE 8000

# Jalankan aplikasi
CMD ["python", "src/app.py"]
