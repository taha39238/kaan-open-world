# KAAN Açık Dünya — İlerleme Kaydı (`PROGRESS.md`)

> Durum kontrol noktası: Kullanıcı *"Devam et"* dediğinde kaldığı kilometre taşından devam edilir.

## Tamamlanan Kilometre Taşları
- [x] **M0 — Disk Temizliği, Godot 4.8 Kurulumu ve Proje İskeleti** (`485c6ad`)
- [x] **M1 — Gerçek Türkiye Kıyı/Dağ Haritası (DEM + Uydu + Akdeniz + Atmosfer)** (`d036ca3`)
- [x] **M2 — Blender 4.5 ile KAAN, TCG Anadolu, Hava Üssü, Hedef Dron ve Gökdoğan 3B Modelleri** (`d036ca3`)
- [x] **M3 — Gerçekçi Aerodinamik Uçuş Fiziği (FBW, G-LOC, İniş Takımı, Gemi İnişi) ve 5 Kamera** (`305e277`)
- [x] **M4 — Görsel Efektler (Art Yakıcı, Heat-Haze, Buhar Konisi), 3B HUD/MFD ve Silah/Dron Muharebesi** (`1d7ea54`)
- [x] **M5 — Katmanlı Jet Sesleri + Türkçe Askeri Telsiz (Edge-TTS + FFmpeg DSP + Gecikmeli Patlama)**
  - `tools/build_audio.py` ile 17 kesintisiz döngülü/tekil `.ogg` SFX ve 22 adet Edge-TTS + FFmpeg telsiz filtreli Türkçe ses dosyası üretildi ve doğrulandı.
  - `AudioManager` kanopi kapanınca `Exterior` ses yolunu 960 Hz low-pass ile fiziksel olarak boğar, patlama seslerini tam ses hızı gecikmesiyle (`mesafe / 343 m/s`) ve kamera sarsıntısıyla çalar.
- [x] **M6 — Fotoğraf Modu (F12), 60 sn Tekrar (R), Gece Uçuş İzi (L), Taktik Harita (M) ve Senaryo Menüsü (Esc)**
  - `PhotoModeUI`, `ReplayRecorder` (20 Hz × 1200 kare), `FlightPathRibbon`, `TacticalMapUI`, `PauseMenuUI` eklendi.
  - Doğrulama: `--headless -- --test-m5` → `Loaded SFX count: 17`, `Loaded Radio count: 22`, **Exit 0**.
- [x] **M7 — Acımasız Görsel Eleştirmen + Acemi Test Pilotu QA ve Tek Tıkla Başlatıcı**
  - `scripts/qa/qa_harness.gd` (`--qa-run`) ile 8 senaryo PNG'si (RTX 3050 6GB Forward+ Vulkan) ve Acemi Test Pilotu (Clumsy Bot) doğrulaması tamamlandı.
  - Görsel düzeltmeler uygulandı ve doğrulandı: MFD/HUD UV tersliği düzeltildi, Photo Mode'da HUD gizlendi, bulut ve deniz shader'larındaki kare grid artefaktları quintic C2 gürültüsü ile giderildi, art yakıcı konisi + yumuşak partikül dokuları yenilendi, `PhysicsServer3D` ile senaryo ışınlanma reset'i düzeltildi.
  - Doğrulama metrikleri (`--qa-run`, **Exit 0**): `FPS: 57.4`, `Max Cam Switch: 16.7 ms`, `Static RAM: 104.2 MB`, 8 QA PNG'sinin tamamında (`1920x1055`) `magenta=0.0000%`.
  - Clumsy Bot sonuçları: High-G (`Peak G=10.71 | Peak Blackout=0.68 | Recovered Blackout=0.00`), Motor Kesme/Yeniden Başlatma (`RPM off=0.34 -> RPM on=0.68`), Gemi İnişi (`score: 100`, `"TCG ANADOLU — MÜKEMMEL İNİŞ! (3. TEL)"`, `sink_mps: 0.0165`, `centerline_err_m: 0.067`).
  - Tek tıkla başlatıcı eklendi: `C:\Dev\KAAN_OpenWorld\KAAN_Oyna.bat` (veya doğrudan `C:\Dev\Tools\Godot\Godot_v4.8-stable_win64.exe --path C:\Dev\KAAN_OpenWorld`).
