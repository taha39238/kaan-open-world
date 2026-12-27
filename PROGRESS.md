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
- [x] **V2 Kalite Revizyonu — Sıfır Sapmalı Mouse-Aim FBW, Temiz HUD ve Müze Kalitesi KAAN + 6 Yer İşareti**
  - **Uçuş & Kamera (`flight_model.gd`, `aircraft_camera.gd`, `game_state.gd`)**: Yakalanmamış imleç kaynaklı sağa çekme hatası tamamen giderildi; göreceli `MOUSE_MODE_CAPTURED` 3B hedef nişangâhı + War Thunder / Ace Combat tarzı FBW Eğitmeni (otomatik 1G trim, yatış/dönüş koordinasyonu, `U` ile Klavye/Fare geçişi, `RMB` ile serbest bakış) ve lup atmaya dayanıklı tekilliksiz takip kamerası eklendi.
  - **Temiz Arayüz (`cockpit_hud.gd`, `mfd_display.gd`, `pause_menu.gd`)**: Ekran ortasını kaplayan yeşil çizim arayüzü harici kameralarda kaldırıldı (`H` ile `Sade / Taktik / Gizli`); şeffaf köşe panelleri, 3B nişangâh halkası, 768×768 kokpit HUD camı ve 480×320 WAD 3'lü MFD panelleri düzenlendi.
  - **Müze Kalitesi TUSAŞ KAAN (`tools/blender_build_kaan.py`, `tools/generate_textures.py`, `kaan_vfx.gd`)**: 4K parçalı (splinter) kamuflaj PBR haritaları, 16 pedallı titanyum F110 nozülleri (alev tutucu halkalar + püskürtme çubukları + dinamik `NozzleGlow_L/R`), çift parçalı motor yuvaları, merkezi kuyruk iğnesi (beavertail sting), 26° eğimli dikey kuyruklar, S-kanallı DSI hava alıkları, damla kanopi, oturan pilot ve çift katmanlı art yakıcı alev konisi yapıldı.
  - **Türkiye Dünyası & Yeni Yer İşaretleri (`build_turkey_terrain.py`, `blender_build_landmarks.py`, `world_scenery.gd`, `cloud_field.gd`, `ship_wake.gdshader`)**: Morfolojik temizlemeli yumuşak SDF kıyı şeridi, kireçtaşı triplanar kaya/şerit dokusu, animasyonlu Kelvin V-dümen izi shader'ı (`TCG Anadolu` + refakat firkateynleri), 625 hacimli kümeden oluşan 3B bulut katmanı, Kemer Viyadüğü (hareketli araç trafiği + 6. `VIADUCT_LOW_PASS` senaryosu), Kemer Marina ve yatlar, 420 Akdeniz villası + 140 çok katlı otel, 5.200 çam ağacı ve Tahtalı 2.330m zirve radar istasyonu eklendi.
  - **Son Doğrulama (`--test-m5` + `--qa-run`, Exit 0)**: `57.7 FPS` (RTX 3050 GPU), `Max Cam Switch: 28.0 ms`, `Static RAM: 124.2 MB`, Sıfır Sapma (`Roll=0.000 deg | HeadingDrift=0.000 deg | VSI=0.182 m/s | PASS=true`), High-G (`Peak G=11.48 | Peak Blackout=0.84 | Recovered Blackout=0.00`), Motor (`RPM off=0.18 -> RPM on=0.81`), Gemi İnişi (`score: 100`, `"TCG ANADOLU — MÜKEMMEL İNİŞ! (3. TEL)"`), tüm 23 QA/Blender PNG dosyasında `magenta=0.0000%`.
