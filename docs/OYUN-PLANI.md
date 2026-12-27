# OYUN-PLANI — KAAN Açık Dünya (GÖKVATAN Kalite Standardı)

## 1. Konsept ve Kapsam
- **Başlık:** KAAN Açık Dünya Uçuş Simülatörü (Godot 4.8 Forward+ · Windows 64-bit)
- **Odak:** Tek kahraman uçak (**TUSAŞ KAAN — Milli Muharip Uçak**), gerçekçi aerodinamik fizik, yüksek görsel kalite, katmanlı ses + gecikmeli patlamalar ve yaşayan kıyı/deniz açık dünyası.
- **Harita:** Gerçek Türkiye Akdeniz kıyı topografyası (Antalya / Kemer – Tahtalı Dağı 2.300m kireçtaşı zirveleri ve derin Akdeniz, ~32 km × 32 km DEM + uydu görüntüsü).
- **Ana Noktalar:**
  - Havada Başlangıç (Varsayılan): Akdeniz kıyısı üzerinde 1.800 m irtifada aktif uçuş.
  - Kıyı Hava Üssü (`Sarıyar / Kemer Ana Üs`): 2.600 m × 45 m pist, hangarlar, PAPI & gece pist ışıkları.
  - Açık Denizde `TCG Anadolu (L-400)`: 231 m uzunluk, 12° kayakla atlama (ski-jump) rampası, ada üst yapısı, gece güverte aydınlatması, iniş puanlama sistemi.
  - 8 otonom hedef dron + Gökdoğan BVR füzesi + 20 mm döner top.

## 2. Vazgeçilmez 4 İmza An
1. **3B Kokpit & Canlı HUD/MFD:** Önden menteşeli kanopinin kapanması (`K`) ile dış motor/rüzgar sesinin fiziksel olarak boğulması, 3B cam HUD nişangâh ve canlı radar/motor MFD ekranları.
2. **Alçak İrtifa Deniz & Zemin Tepkisi:** Denize `< 55 m` yaklaşınca su yüzeyinde açılan V-köpük izi ve su spreyi; 9–10G'de pilot görüş kararması (G-LOC) ve nefes/kalp sesi; Mach 0.96–1.03 transonik buhar konisi.
3. **Art Yakıcı, Gecikmeli Ses & Gökdoğan İmhası:** `1 km`'de `~3 saniye` sonra gelen ses hızı gecikmeli patlama şoku (`mesafe / 343 m/s`), kamera sarsıntısı ve duman sütunu.
4. **TCG Anadolu Güverte İnişi & Gece Uçuş İzi:** Hareketli güverte yaklaşması, çökme hızı / merkez eksen / durma mesafesi puanlaması (`0–100`), gece gökyüzünde o gün uçtuğun rotanın ışıklı çizilmesi + `F12` Fotoğraf Modu + `R` 60 sn Tekrar.

## 3. Donanım & Bütçe Hedefi (RTX 3050 6 GB Laptop GPU)
- **Hedef Çözünürlük & Kare Hızı:** 1080p'de ≥ 60 FPS, toplam RAM < 4 GB, VRAM < 3.5 GB.
- **Bu Bir Çerçevedir:** Görsel, fizik ve ses derinliğini artıran her iyileştirme memnuniyetle uygulanır.
