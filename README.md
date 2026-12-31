# KAAN Open World — TUSAŞ KAAN Açık Dünya 3B Uçuş Simülatörü

Godot Engine **4.8 (Forward+ / Vulkan)** üzerinde geliştirilmiş, gerçek Antalya / Kemer / Tahtalı Dağı topografyası, Akdeniz okyanus/atmosfer sistemi, **TCG Anadolu** uçak gemisi ve **Sarıyar Hava Üssü** içeren 3 boyutlu TUSAŞ KAAN uçuş ve muharebe simülatörü.

---

## İndir ve Oyna (Windows)

Godot kurulumu gerekmeden doğrudan oynayabilirsiniz:

1. [GitHub Releases sayfasından](https://github.com/taha39238/kaan-open-world/releases/latest) en güncel `KAAN_OpenWorld-v*-win64.zip` dosyasını indirin.
2. Zip arşivini bir klasöre çıkartın (`KAAN_OpenWorld.exe` ve `KAAN_OpenWorld.pck` aynı klasörde bulunmalıdır).
3. `KAAN_OpenWorld.exe` dosyasını çalıştırın.

**Sistem Gereksinimleri:**
- Windows 10 / 11 (64-bit)
- Vulkan destekli ekran kartı (DirectX/Vulkan güncel sürücü)

---

## Özellikler

- **Gerçek Türkiye Bölgesi & Yer İşaretleri:** 32×32 km DEM yükseklik haritası ve uydu dokusu (Kemer, Tahtalı Dağı 2.330 m zirve radarı, D400 karayolu + hareketli trafik, Kemer Viyadüğü, Kemer Marina, Sarıyar Hava Üssü ve refakat firkateynleriyle seyreden **TCG Anadolu**).
- **3B TUSAŞ KAAN & Detaylı Kokpit:** Parçalı (splinter) kamuflaj, 16 pedallı F110 nozülleri, şok elmaslı ve halo efektli art yakıcı, heat-haze, LEX buharı, kanat ucu vorteksleri, çerçeveli 3B kokpit, HUD camı ve 3 panoramik MFD ekranı.
- **8 Oynanabilir Senaryo (`Esc` Menüsü):**
  1. `FREE_FLIGHT_AIR` — Akdeniz Hava Sahası Serbest Uçuş
  2. `CARRIER_APPROACH` — TCG Anadolu Yaklaşma ve Kancalı İniş
  3. `DRONE_INTERCEPT` — Hedef Dron Önleme
  4. `NIGHT_FLIGHT` — Gece Uçuşu ve Gece Uçuş İzi
  5. `RUNWAY_TAKEOFF` — Sarıyar Hava Üssü Pist Kalkışı
  6. `VIADUCT_LOW_PASS` — Kemer Viyadüğü Alçak Geçiş
  7. `DOGFIGHT_INTERCEPT` — Saldırgan Jet İt Dalaşı (Flare aldatmalı)
  8. `FLEET_DEFENSE` — Donanma Hava Savunma
- **Uçuş & Muharebe Sistemleri:** Sıfır sapmalı Mouse-Aim FBW, doğrudan Klavye ve tam Gamepad (titreşim dahil) desteği; **GÖKDOĞAN BVR**, **BOZDOĞAN WVR** füzeleri, **20mm top** ve magnezyum **flare** karşı tedbiri.
- **Ses & Telsiz:** 17 katmanlı jet/kokpit/çevre SFX ve 22 Türkçe askeri telsiz konuşması (kanopi kapanınca fiziksel low-pass izolasyon ve ses hızı gecikmeli patlama).
- **Araçlar:** Fotoğraf Modu (`F12`), 60 sn Uçuş Tekrarı (`R`), Taktik Harita (`M`), Günün Saati (`T`), Performans/FPS Göstergesi (`F3`).

---

## Kontroller

### Uçuş & Kontroller
| Tuş / Giriş | İşlev |
| :--- | :--- |
| `U` | Kontrol Modu Geçişi (`FARE` / `KLAVYE` / `GAMEPAD`) |
| `Fare` / `Ok Tuşları` / `A` `D` | Yunuslama (Pitch) ve Yatış (Roll) |
| `Sağ Tık (RMB)` | Mouse-Aim modunda serbest bakış |
| `Q` / `E` | Dümen (Yaw Sol / Sağ) |
| `W` / `S` | Gaz Artır (+Art Yakıcı) / Gaz Azalt |
| `O` | Otopilot: Kanatları Düzle |

### Uçak Sistemleri & Muharebe
| Tuş | İşlev |
| :--- | :--- |
| `G` | İniş Takımı Aç / Kapat |
| `F` | Flaplar |
| `J` | Yakalama Kancası (TCG Anadolu iniş) |
| `B` / `X` | Tekerlek Freni / Hava Freni |
| `K` | Kanopi Aç / Kapat |
| `I` | Motoru Aç / Kapat |
| `1` | Silah Seçimi (`GÖKDOĞAN BVR`, `BOZDOĞAN WVR`, `20MM TOP`) |
| `Tab` | Hedef Kilitleme |
| `Enter` | Füze Ateşle (veya düşüş sonrası yeniden dene) |
| `Space` | 20mm Top Ateşle |
| `Z` | Flare Bırak |

### Kamera, Arayüz & Araçlar
| Tuş | İşlev |
| :--- | :--- |
| `C` | Kamera Açısı Değiştir (Takip / Kokpit / Yakın Kuyruk / Serbest vb.) |
| `V` | Füze Kamerası |
| `H` | HUD Modu (`Sade` / `Taktik` / `Gizli`) |
| `M` | Taktik Harita |
| `F12` | Fotoğraf Modu |
| `R` | 60 sn Uçuş Tekrarı |
| `L` | Gece Uçuş İzi |
| `T` | Günün Saatini Değiştir |
| `F3` | Canlı FPS ve Performans Göstergesi |
| `F11` | Tam Ekran / Pencereli Geçişi |
| `Esc` | Duraklatma, Kalite ve Senaryo Menüsü |

> **Gamepad:** Sol Çubuk (Yunuslama/Yatış), Sağ Çubuk (Bakış), `RT`/`LT` (Gaz/Fren), `LB`/`RB` (Dümen), `A` (Top), `B` (Füze), `X` (Silah), `Y` (Hedef Kilidi), `L3` (Flare), `R3` (Kamera), `D-Pad` (Otopilot/İniş Takımı/Flap/Hava Freni), `Start` (Menü), `Back` (Harita).

---

## Kaynak Koddan Çalıştırma (Geliştiriciler İçin)

1. [Godot Engine 4.8-stable](https://godotengine.org/) sürümünü indirin.
2. Depoyu klonlayın:
   ```bash
   git clone https://github.com/taha39238/kaan-open-world.git
   cd kaan-open-world
   ```
3. Projeyi çalıştırın:
   ```bash
   Godot_v4.8-stable_win64.exe --path .
   ```
4. Headless doğrulama testi:
   ```bash
   Godot_v4.8-stable_win64_console.exe --headless --path . -- --test-m5
   ```
