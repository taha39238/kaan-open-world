# KAAN Açık Dünya — İlerleme Kaydı (`PROGRESS.md`)

> Durum kontrol noktası: Kullanıcı *"Devam et"* dediğinde kaldığı kilometre taşından devam edilir.

## Tamamlanan Kilometre Taşları
- [x] **M0 — Disk Temizliği, Godot 4.8 Kurulumu ve Proje İskeleti**
  - Onaylı 8 önbellek/temp klasörü temizlendi (`82,94 GiB → 90,83 GiB`, **7,89 GiB / ~8,47 GB** alan açıldı). Docker ve Whisper modellerine dokunulmadı.
  - `Godot_v4.8-stable_win64` (`4.8.stable.official.6b1d9928d`) `C:\Dev\Tools\Godot\` içine kuruldu (SHA256 doğrulandı).
  - `C:\Dev\KAAN_OpenWorld\` iskeleti, `project.godot` (Forward+, 1920x1080, MSAA 4x, Shadow Atlas 4096), `docs/OYUN-PLANI.md`, `docs/HIS.md`, `docs/INTERFACES.md`, `GameState` ve `AudioManager` eklendi.
  - Doğrulama: `Godot_v4.8-stable_win64_console.exe --headless --path C:\Dev\KAAN_OpenWorld --quit` → **Exit 0, hatasız**.

## Sıradaki Adımlar
- [ ] **M1 — Gerçek Türkiye Kıyı/Dağ Haritası (DEM + Uydu + Akdeniz + Atmosfer)**
- [ ] **M2 — Blender 4.5 ile KAAN, TCG Anadolu, Hava Üssü, Hedef Dron ve Gökdoğan 3B Modelleri**
- [ ] **M3 — Gerçekçi Aerodinamik Uçuş Fiziği (FBW, G-LOC, İniş Takımı, Gemi İnişi) ve 5 Kamera**
- [ ] **M4 — Görsel Efektler (Art Yakıcı, Heat-Haze, Buhar Konisi), 3B HUD/MFD ve Silah/Dron Muharebesi**
- [ ] **M5 — Katmanlı Jet Sesleri + Türkçe Askeri Telsiz (Edge-TTS + FFmpeg DSP + Gecikmeli Patlama)**
- [ ] **M6 — Fotoğraf Modu (F12), 60 sn Tekrar (R), Gece Uçuş İzi, Taktik Harita (M) ve Senaryo Menüsü (Esc)**
- [ ] **M7 — Acımasız Görsel Eleştirmen + Acemi Test Pilotu QA ve Tek Tıkla Başlatıcı**
