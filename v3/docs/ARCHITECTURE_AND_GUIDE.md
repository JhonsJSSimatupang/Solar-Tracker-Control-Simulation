# Panduan Arsitektur & Verifikasi — Solar Tracker Control Simulation

Dokumen ringkas berbahasa Indonesia ini melengkapi [System Design](SYSTEM_DESIGN.md) dan [Capstone Report](CAPSTONE_REPORT.md) dengan peta lengkap modul, arsitektur kendali hibrida, dan hasil verifikasi MATLAB/Simulink terbaru.

## 1. Tujuan & Pertanyaan Rekayasa
Sistem memodelkan dan mengendalikan pelacak surya dua sumbu (**Azimuth** & **Elevation/Tilt**) untuk lokasi **Malang, Jawa Timur (`-7.9666° LS, 112.6326° BT, UTC+7`)** dalam rangka **MathWorks Challenge Project #249**. Pertanyaan rekayasa utamanya adalah:
> *Apakah tambahan energi listrik PV dari pelacakan dua sumbu masih menghasilkan keuntungan bersih (Net Energy Gain) yang signifikan setelah dikurangi konsumsi energi listrik motor DC dan worm gear pada kedua sumbu?*

## 2. Arsitektur Kendali Berlapis
1. **Ephemeris Astronomis NOAA/Meeus (`src/sun_position/solar_position.m`, `target_angles.m`)**:
   - Akurasi `< 0.01°` terhadap standar NREL SPA.
   - Konversi sudut target panel `target_tilt = 90° - sun_elevation` dengan batas mekanis `[0°, 85°]` untuk menghindari singularitas zenit dan beban angin berlebih.
2. **Koreksi Optik LDR 4-Kuadran Opsional (`src/controllers/hybrid_ldr_trim.m`)**:
   - Jembatan diferensial optik (`Top/Bottom` & `East/West`) dengan otoritas terbatas `±5.0°`, *deadband* `0.02 V`, ambang iradiansi `0.25 kW/m²`, serta *fault guard* `[0.05 V, 4.95 V]`.
   - Jika iradiansi rendah (mendung/fajar/senja) atau sensor LDR *open/short circuit*, koreksi otomatis kembali ke `0°` (*graceful fallback* ke astronomis murni).
   - Diaktifkan secara opsional melalui `run_project('HybridMode', true)` agar metrik baseline regresi tetap 100% terjaga.
3. **Deteksi Fault & Mode Supervisi (`src/controllers/detect_tracker_fault.m`, `tracker_mode_logic.m`)**:
   - Memantau anomali encoder (`NaN`, di luar rentang, lonjakan ekstrem), arus berlebih (`> 105%` batas 5 A), *motor stall* berkepanjangan (`≥ 10 V` dengan laju `< 0.05°/s`), serta status sensor LDR.
   - Hierarki prioritas keselamatan: `FAULT_SAFE` (terkunci sampai reset eksplisit) > `WIND_STOW` (histeresis masuk `≥ 15 m/s`, keluar `≤ 12 m/s`, panel rata `0°`) > `NIGHT_STOW` (histeresis elevasi `0°` / `2°`) > `CLOUD_HOLD` (`cloudCover ≥ 0.7`) > `DEADBAND_HOLD` (`0.5°`) > `DAY_TRACK`.
4. **Dua Tingkat Model Plant (`models/`)**:
   - **Baseline (`solar_tracker.slx`)**: Model orde tereduksi `ode4` langkah `1 s` untuk simulasi 24 jam penuh (86.401 sampel dalam ~8 detik).
   - **Physical Plant (`solar_tracker_plant.slx` + `build_axis_plant.m`)**: Primitif Simscape Electrical & Mechanical (`Ra = 1.2 Ω`, `La = 0.5 mH`, `Kt = Ke = 0.05`, batas arus `5 A`, tegangan bus `24 V`, rasio worm gear `100:1` azimuth & `150:1` elevation, gesekan Coulomb + viskos, torsi gravitasi `m·g·L·cos(tilt)` dan torsi angin) dengan PID penuh (filter derivatif pada pengukuran `Kd·wf·s/(s+wf)`, anti-windup, rate limiter `2400 V/s`, langkah kontrol `10 ms`).

## 3. Ringkasan Hasil Verifikasi Terukur (MATLAB R2025b / R2026a / R2026b)

| Pengujian | Skrip | Hasil Terukur | Status |
|---|---|---|---|
| Unit test suite | `tests/run_unit_tests.m` | 67/67 lulus (8 file uji) | PASS |
| Open-loop axis plant | `models/verify_axis_plant.m` | 4/4 (`457.955 rad/s`, `5.000 A`, `0.371 s`, `24.000 V`) | PASS |
| Closed-loop plant validation | `models/validate_tracker_plant.m` | 14/14 (OS `8.07%`/`6.84%`, settle `7.43 s`/`7.18 s`, RMSE `0.0108°`/`0.0099°`) | PASS |
| Simulasi harian 24 jam | `run_project.m` | Azimuth RMSE `0.1866°`, Tilt RMSE `0.0778°` (identik lintas versi) | PASS |
| Akuntansi energi bersih | `src/energy/compare_daily_energy.m` | Fixed `1.836 kWh` vs Single-Axis net `2.289 kWh` (`+24.7%`) vs Dual-Axis net `2.413 kWh` (`+31.4%`) | PASS |
| Skenario operasi & fault | `src/analysis/run_operating_scenarios.m` | 7/7 lulus (`SC-01`–`SC-07`), termasuk `WIND_STOW` & `FAULT_SAFE` latch/reset | PASS |
| Robustness & actuator effort | `models/validate_robustness_and_effort.m` | 4/4 lulus (`±10%` plant, noise `0.05°`, gust `2→10 N·m` recover `10.35 s`) | PASS |
| Analisis statis kode | `checkcode` | 0 pesan/peringatan di seluruh file `.m` | PASS |

## 4. Perintah Eksekusi Utama

```matlab
% 1. Simulasi utama 24 jam (baseline / hybrid)
[simOut, metrics] = run_project();
[simOutH, metricsH] = run_project('HybridMode', true, 'WriteFiles', false);

% 2. Validasi seluruh skenario operasi & fault (SC-01..SC-07)
sc = run_operating_scenarios('WriteFiles', true);

% 3. Validasi robustness & grafik beban aktuator (RB-01..RB-03, I-02)
rb = validate_robustness_and_effort('WriteFiles', true);

% 4. Jalankan seluruh suite pengujian (7 stage default, +robustness & annual opsional)
addpath(genpath('tests'));
summary = run_all_tests('IncludeScenarios', true, 'IncludeRobustness', true);
```
