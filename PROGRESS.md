# KAAN Açık Dünya — İlerleme Kaydı (`PROGRESS.md`)

> Durum kontrol noktası: Kullanıcı *"Devam et"* dediğinde kaldığı kilometre taşından devam edilir.

## Tamamlanan Kilometre Taşları
- [x] **M0 — Disk Temizliği, Godot 4.8 Kurulumu ve Proje İskeleti** (`485c6ad`)
- [x] **M1 — Gerçek Türkiye Kıyı/Dağ Haritası (DEM + Uydu + Akdeniz + Atmosfer)** (`d036ca3`)
- [x] **M2 — Blender 4.5 ile KAAN, TCG Anadolu, Hava Üssü, Hedef Dron ve Gökdoğan 3B Modelleri** (`d036ca3`)
- [x] **M3 — Gerçekçi Aerodinamik Uçuş Fiziği (FBW, G-LOC, İniş Takımı, Gemi İnişi) ve 5 Kamera**
  - `KaanAircraft` (`RigidBody3D`), çoklu yüzey aerodinamiği, FBW, G-LOC, 3 nokta raycast iniş takımı ve TCG Anadolu yakalama kablosu + puanlama sistemi yazıldı.
  - `AircraftCamera` (5 kamera modu + travma sarsıntısı + füze takip kamerası), `TCGAnadolu` ve `CoastalAirbase` çarpışma katmanları eklendi.
  - Doğrulama: `--headless -- --test-m3` testi **Exit 0** ile geçti (`Cruise TAS=191.7 m/s`, `PitchUp+AB=30.2° AB=true`, `RollRight=34.4°`, `Carrier Deck=21.02m`, `Runway=14.08m`).

## Sıradaki Adımlar
- [ ] **M4 — Görsel Efektler (Art Yakıcı, Heat-Haze, Buhar Konisi), 3B HUD/MFD ve Silah/Dron Muharebesi**
- [ ] **M5 — Katmanlı Jet Sesleri + Türkçe Askeri Telsiz (Edge-TTS + FFmpeg DSP + Gecikmeli Patlama)**
- [ ] **M6 — Fotoğraf Modu (F12), 60 sn Tekrar (R), Gece Uçuş İzi, Taktik Harita (M) ve Senaryo Menüsü (Esc)**
- [ ] **M7 — Acımasız Görsel Eleştirmen + Acemi Test Pilotu QA ve Tek Tıkla Başlatıcı**
