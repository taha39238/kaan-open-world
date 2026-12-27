# HİS & DUYGU TASARIMI (`HIS.md`)

> GÖKVATAN'dan alınan en ucuz ve en yüksek etkili gerçekçilik ilkeleri:

1. **En Etkili Üçlü:**
   - **Gecikmeli Ses:** Patlama/sonik darbe uzaklığa göre `delay = distance / 343.0` saniye sonra duyulur.
   - **Uzaklığa Göre Ses Katmanı:** Yakın patlamada keskin yüksek frekans çatlaması; uzak patlamada yalnızca boğuk derin sub-bass gümbürtü (`AudioEffectLowPassFilter`).
   - **Sese ve Hıza Bağlı Sarsıntı:** Art yakıcı ateşlenmesinde, yüksek dinamik basınç (`qbar`), stall titreşiminde (`alpha > 22°`), yakın patlamada ve iniş temasında kameraya fiziksel travma/sarsıntı verilir.

2. **Kokpit İzolasyonu:**
   - Kanopi açıkken dış rüzgar ve motor gürültüsü tamdır (`18.000 Hz` cutoff).
   - Kanopi kapanınca (`K`) `Exterior` ses veriyolu `~950 Hz` alçak geçiren filtreye yumuşakça iner; pilot kendi nefesini, aviyonik/uyarı bip seslerini ve telsiz konuşmalarını net duyar.

3. **Zemin & Deniz Farkındalığı:**
   - **Su Yakınlığı:** Deniz üzerinde `AGL < 55 m` ve hız `> 80 m/s` iken su spreyi + köpük izi + hafif hava yastığı (ground effect) kaldırması hissedilir.
   - **Arazi Yakınlığı:** `AGL < 120 m` ve dik dalışta HUD'da `ÇEK YUKARI` uyarısı + sesli ikaz + zemin yansıması/rüzgar yükselmesi.
   - **Yüksek G Fizyolojisi:** `G > 6.5` uzun sürerse kademeli tünel görüşü, renk solması, G-nefes zorlanması; `G > 9.5` kısa süreli tam kararma (blackout) ve G bırakılınca hızlı toparlanma.
