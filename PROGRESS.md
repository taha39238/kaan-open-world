# KAAN Açık Dünya — İlerleme Kaydı (`PROGRESS.md`)

> Durum kontrol noktası: Kullanıcı *"Devam et"* dediğinde kaldığı kilometre taşından devam edilir.

## Tamamlanan Kilometre Taşları
- [x] **M0 — Disk Temizliği, Godot 4.8 Kurulumu ve Proje İskeleti** (`485c6ad`)
- [x] **M1 — Gerçek Türkiye Kıyı/Dağ Haritası (DEM + Uydu + Akdeniz + Atmosfer)** (`d036ca3`)
- [x] **M2 — Blender 4.5 ile KAAN, TCG Anadolu, Hava Üssü, Hedef Dron ve Gökdoğan 3B Modelleri** (`d036ca3`)
- [x] **M3 — Gerçekçi Aerodinamik Uçuş Fiziği (FBW, G-LOC, İniş Takımı, Gemi İnişi) ve 5 Kamera** (`305e277`)
- [x] **M4 — Görsel Efektler (Art Yakıcı, Heat-Haze, Buhar Konisi), 3B HUD/MFD ve Silah/Dron Muharebesi**
  - `KaanVFX` (pulsing Mach şok elmaslı art yakıcılar, screen-space `heat_haze`, kanat ucu yoğuşma izi, Mach buhar konisi, çok katmanlı patlama ve lastik dumanı).
  - `CockpitHUD` + `MFDDisplay` (3B kokpit camı SubViewport HUD, 3 adet canlı MFD ekranı: Taktik Radar / PFD / Motor-Mühimmat, dış görünüm HUD, G-LOC kararma, hedef kilit elması).
  - 8 otonom devriye atan `TargetDrone`, oransal güdümlü `GokdoganMissile` ve `CannonSystem` (20 mm top).
  - Doğrulama: `--headless -- --test-m4` testi hatasız **Exit 0** (`8 dron`, Gökdoğan önlemesi ile `1 imha`).

## Sıradaki Adımlar
- [ ] **M5 — Katmanlı Jet Sesleri + Türkçe Askeri Telsiz (Edge-TTS + FFmpeg DSP + Gecikmeli Patlama)**
- [ ] **M6 — Fotoğraf Modu (F12), 60 sn Tekrar (R), Gece Uçuş İzi, Taktik Harita (M) ve Senaryo Menüsü (Esc)**
- [ ] **M7 — Acımasız Görsel Eleştirmen + Acemi Test Pilotu QA ve Tek Tıkla Başlatıcı**
