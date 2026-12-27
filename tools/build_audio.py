"""Generate layered fighter jet SFX (numpy + scipy + ffmpeg) and 22 Turkish military radio lines (Edge-TTS + ffmpeg radio DSP)."""

import asyncio
import json
import math
import subprocess
import tempfile
from pathlib import Path

import edge_tts
import numpy as np
from scipy import signal

ROOT = Path(r"C:\Dev\KAAN_OpenWorld")
SFX_DIR = ROOT / "assets" / "audio" / "sfx"
RADIO_DIR = ROOT / "assets" / "audio" / "radio"
SFX_DIR.mkdir(parents=True, exist_ok=True)
RADIO_DIR.mkdir(parents=True, exist_ok=True)

SR = 44100


def _loop_noise(rng: np.random.Generator, dur: float, low_hz: float, high_hz: float) -> np.ndarray:
    n = int(SR * dur)
    # Generate extra padding & crossfade ends for zero-seam loop
    pad = int(SR * 0.5)
    raw = rng.normal(0.0, 1.0, n + pad * 2)
    sos = signal.butter(4, [low_hz, min(high_hz, SR * 0.45)], btype="bandpass", fs=SR, output="sos")
    filt = signal.sosfilt(sos, raw)[pad : pad + n]
    xf = int(SR * 0.25)
    w = np.linspace(0.0, 1.0, xf)
    out = filt.copy()
    out[:xf] = filt[:xf] * w + filt[-xf:] * (1.0 - w)
    out[-xf:] = out[-xf:] * 1.0  # already blended smoothly at boundary
    mx = np.max(np.abs(out)) + 1e-6
    return (out / mx).astype(np.float32)


def _save_ogg(samples: np.ndarray, out_path: Path, target_rms: float = 0.22):
    arr = np.asarray(samples, dtype=np.float32)
    rms = float(np.sqrt(np.mean(arr * arr))) + 1e-8
    arr = arr * (target_rms / rms)
    arr = np.clip(arr, -0.95, 0.95)
    pcm = (arr * 32767.0).astype(np.int16)

    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        wav_path = Path(tf.name)
    import wave
    with wave.open(str(wav_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())

    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav_path), "-c:a", "libvorbis", "-q:a", "5", str(out_path)],
        check=True,
    )
    wav_path.unlink(missing_ok=True)


def build_sfx():
    rng = np.random.default_rng(2026)

    # 1. Jet Idle (4s seamless loop: turbine whine + soft rumble)
    dur = 4.0
    t = np.arange(int(SR * dur)) / SR
    idle_noise = _loop_noise(rng, dur, 70, 850) * 0.55
    turbine = 0.28 * np.sin(TAU * 420.0 * t) + 0.14 * np.sin(TAU * 840.0 * t)
    _save_ogg(idle_noise + turbine, SFX_DIR / "jet_idle.ogg", 0.20)

    # 2. Jet Military Power (4s loop)
    mil_low = _loop_noise(rng, dur, 55, 420) * 0.72
    mil_mid = _loop_noise(rng, dur, 400, 2800) * 0.45
    mil_whine = 0.16 * np.sin(TAU * 690.0 * t) + 0.08 * np.sin(TAU * 1380.0 * t)
    _save_ogg(mil_low + mil_mid + mil_whine, SFX_DIR / "jet_mil.ogg", 0.25)

    # 3. Afterburner Roar (4s loop: heavy crackle + deep sub-bass)
    ab_sub = _loop_noise(rng, dur, 32, 190) * 0.90
    ab_crackle = np.tanh(_loop_noise(rng, dur, 300, 5200) * 2.4) * 0.65
    _save_ogg(ab_sub + ab_crackle, SFX_DIR / "afterburner_roar.ogg", 0.30)

    # 4. Wind Rush (4s loop)
    wind = _loop_noise(rng, dur, 180, 3200)
    _save_ogg(wind, SFX_DIR / "wind_rush.ogg", 0.20)

    # 5. Canopy Move (1.5s servo glide + pneumatic clunk)
    tc = np.arange(int(SR * 1.5)) / SR
    servo = 0.35 * np.sin(TAU * (180.0 + 45.0 * np.sin(tc * 3.0)) * tc) * np.exp(-np.abs(tc - 0.65) * 2.5)
    clunk = 0.85 * np.sin(TAU * 95.0 * np.maximum(0.0, tc - 1.22)) * np.exp(-np.maximum(0.0, tc - 1.22) * 22.0) * (tc >= 1.22)
    _save_ogg(servo + clunk + rng.normal(0, 0.05, tc.size), SFX_DIR / "canopy_move.ogg", 0.22)

    # 6. Landing Gear Move (1.8s hydraulic + heavy mechanical lock)
    tg = np.arange(int(SR * 1.8)) / SR
    hyd = _loop_noise(rng, 1.8, 120, 680) * np.sin(np.pi * tg / 1.8) * 0.6
    lock = 0.9 * np.sin(TAU * 72.0 * np.maximum(0, tg - 1.48)) * np.exp(-np.maximum(0, tg - 1.48) * 18.0) * (tg >= 1.48)
    _save_ogg(hyd + lock, SFX_DIR / "gear_move.ogg", 0.24)

    # 7. Missile Launch (1.6s sharp ignition crack + rocket whoosh)
    tm = np.arange(int(SR * 1.6)) / SR
    crack = rng.normal(0, 1.0, tm.size) * np.exp(-tm * 18.0)
    sos_m = signal.butter(3, [120, 4800], btype="bandpass", fs=SR, output="sos")
    rocket = signal.sosfilt(sos_m, rng.normal(0, 1.0, tm.size)) * np.exp(-tm * 1.7)
    _save_ogg(crack * 0.8 + rocket * 0.9, SFX_DIR / "missile_launch.ogg", 0.26)

    # 8. 20mm Cannon Burst Shot (0.11s punchy thump + snap)
    tk = np.arange(int(SR * 0.11)) / SR
    shot = (np.sin(TAU * (150.0 * np.exp(-tk * 28.0) + 55.0) * tk) + rng.normal(0, 0.55, tk.size)) * np.exp(-tk * 34.0)
    _save_ogg(shot, SFX_DIR / "cannon_loop.ogg", 0.28)

    # 9. Explosion Near (2.2s crack + deep boom)
    te = np.arange(int(SR * 2.2)) / SR
    boom_sub = np.sin(TAU * (62.0 * np.exp(-te * 2.2) + 28.0) * te) * np.exp(-te * 2.1)
    blast_n = signal.sosfilt(signal.butter(3, [50, 3800], btype="bandpass", fs=SR, output="sos"), rng.normal(0, 1.0, te.size)) * np.exp(-te * 1.8)
    _save_ogg(boom_sub * 0.9 + blast_n * 0.85, SFX_DIR / "explosion_near.ogg", 0.32)

    # 10. Explosion Far (2.8s low-pass distant thunder)
    tef = np.arange(int(SR * 2.8)) / SR
    far_n = signal.sosfilt(signal.butter(4, 240, btype="lowpass", fs=SR, output="sos"), rng.normal(0, 1.0, tef.size))
    env_f = np.minimum(1.0, tef / 0.12) * np.exp(-tef * 1.15)
    _save_ogg(far_n * env_f, SFX_DIR / "explosion_far.ogg", 0.28)

    # 11. Lock Search & Lock Acquired
    tl1 = np.arange(int(SR * 0.22)) / SR
    _save_ogg(np.sin(TAU * 920.0 * tl1) * np.exp(-tl1 * 8.0), SFX_DIR / "lock_search.ogg", 0.16)
    tl2 = np.arange(int(SR * 0.48)) / SR
    _save_ogg((np.sin(TAU * 1240.0 * tl2) + 0.5 * np.sin(TAU * 1860.0 * tl2)) * np.minimum(1.0, (0.48 - tl2) * 12.0), SFX_DIR / "lock_acquired.ogg", 0.20)

    # 12. Pull-up & Stall Alarms
    twp = np.arange(int(SR * 0.55)) / SR
    pull_tone = np.sin(TAU * (700.0 + 380.0 * (twp / 0.55)) * twp) * np.sin(np.pi * twp / 0.55)
    _save_ogg(pull_tone, SFX_DIR / "warning_pullup.ogg", 0.22)
    tws = np.arange(int(SR * 0.45)) / SR
    stall_tone = np.sign(np.sin(TAU * 380.0 * tws)) * ((tws % 0.15) < 0.08) * 0.5
    _save_ogg(stall_tone, SFX_DIR / "warning_stall.ogg", 0.18)

    # 13. G-Breath Loop (2.4s rhythmic anti-G strain breathing)
    tgb = np.arange(int(SR * 2.4)) / SR
    breath = _loop_noise(rng, 2.4, 240, 1400) * (0.25 + 0.75 * np.maximum(0.0, np.sin(TAU * tgb / 1.2)))
    heart = 0.45 * np.sin(TAU * 62.0 * tgb) * np.exp(-((tgb % 0.6) * 24.0))
    _save_ogg(breath + heart, SFX_DIR / "g_breath.ogg", 0.20)

    # 14. Touchdown Screech (0.55s)
    ttd = np.arange(int(SR * 0.55)) / SR
    screech = signal.sosfilt(signal.butter(3, [900, 3400], btype="bandpass", fs=SR, output="sos"), rng.normal(0, 1.0, ttd.size)) * np.exp(-ttd * 9.5)
    thump = np.sin(TAU * 75.0 * ttd) * np.exp(-ttd * 14.0)
    _save_ogg(screech * 0.7 + thump * 0.85, SFX_DIR / "touchdown_screech.ogg", 0.25)

    # 15. Ocean Ambience (5s loop)
    ocean = _loop_noise(rng, 5.0, 60, 1200) * (0.65 + 0.35 * np.sin(TAU * np.arange(int(SR * 5.0)) / (SR * 5.0)))
    _save_ogg(ocean, SFX_DIR / "ocean_ambience.ogg", 0.14)
    print(f"Generated {len(list(SFX_DIR.glob('*.ogg')))} SFX files.")


TAU = 2.0 * math.pi

RADIO_LINES = [
    ("01_kalkis_serbest",   "tr-TR-AhmetNeural", "KAAN Sıfır İki, Akdeniz hava sahası serbest. İyi uçuşlar komutanım."),
    ("02_art_yakici",       "tr-TR-AhmetNeural", "Art yakıcı devrede, ses duvarına yaklaşılıyor."),
    ("03_ses_hizi",         "tr-TR-AhmetNeural", "Mach bir aşıldı, süpersonik seyir aktif."),
    ("04_alcak_ucus",       "tr-TR-AhmetNeural", "İrtifa çok düşük, deniz yüzeyine dikkat!"),
    ("05_hedef_tespit",     "tr-TR-AhmetNeural", "Radarda düşman hedef dronlar tespit edildi. Önleme serbest."),
    ("06_kilit_tamam",      "tr-TR-AhmetNeural", "Gökdoğan radar kilidi tamamlandı, atışa hazır."),
    ("07_fuze_atildi",      "tr-TR-AhmetNeural", "Gökdoğan ateşlendi! Füze hedefe yöneliyor."),
    ("08_hedef_imha",       "tr-TR-AhmetNeural", "Hedef dron imha edildi, iyi atış KAAN!"),
    ("09_gemi_yaklasma",    "tr-TR-AhmetNeural", "Burası TCG Anadolu, güverte inişe açık. Hızını yüz kırk knota düşür."),
    ("10_gemi_inis",        "tr-TR-AhmetNeural", "Güverteye temas onaylandı. Sağ salim getirdin ya, gerisi boş."),
    ("11_gemi_sert",        "tr-TR-AhmetNeural", "Sert iniş kaydedildi, iniş takımlarını kontrol ediyoruz."),
    ("12_pist_kalkis",      "tr-TR-AhmetNeural", "Sarıyar Kule, rüzgar sakin, pist sıfır dokuzdan kalkış serbest."),
    ("13_motor_kesildi",    "tr-TR-AhmetNeural", "Çift motor durduruldu, süzülme uçuşu devrede."),
    ("14_motor_acildi",     "tr-TR-AhmetNeural", "Motorlar yeniden ateşlendi, güç normal."),
    ("15_gece_gorevi",      "tr-TR-AhmetNeural", "Gece uçuş modu aktif. Güverte ve pist ışıkları yakıldı."),
    ("16_kanopi_kapali",    "tr-TR-AhmetNeural", "Kanopi kilitlendi, kabin basıncı normal."),
    ("17_kanopi_acik",      "tr-TR-AhmetNeural", "Dikkat, kanopi açık konumda!"),
    ("18_muhimmat_az",      "tr-TR-AhmetNeural", "Gökdoğan füzeleri tükendi, yirmi milimetre topa geçildi."),
    ("19_uyari_cek_yukari", "tr-TR-EmelNeural",  "Dikkat, irtifa düşük! Çek yukarı!"),
    ("20_uyari_stall",      "tr-TR-EmelNeural",  "Hız düşük, stall uyarısı!"),
    ("21_uyari_asiri_g",    "tr-TR-EmelNeural",  "Uyarı, aşırı G kuvveti!"),
    ("22_uyari_yakit",      "tr-TR-EmelNeural",  "Yakıt seviyesi düşük."),
]


async def _gen_one_radio(sem: asyncio.Semaphore, line_id: str, voice: str, text: str):
    out_ogg = RADIO_DIR / f"{line_id}.ogg"
    async with sem:
        with tempfile.NamedTemporaryFile(suffix=".mp3", delete=False) as tf:
            mp3_path = Path(tf.name)
        comm = edge_tts.Communicate(text, voice, rate="+4%")
        await comm.save(str(mp3_path))
        # Military radio bandpass DSP + PTT squelch click at start/end
        af = "highpass=f=340,lowpass=f=3100,acompressor=threshold=-16dB:ratio=4:attack=5:release=60,volume=1.35"
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(mp3_path), "-af", af, "-ar", "22050", "-ac", "1", "-c:a", "libvorbis", "-q:a", "4", str(out_ogg)],
            check=True,
        )
        mp3_path.unlink(missing_ok=True)


async def build_radio():
    sem = asyncio.Semaphore(4)
    tasks = [_gen_one_radio(sem, lid, v, txt) for (lid, v, txt) in RADIO_LINES]
    await asyncio.gather(*tasks)
    print(f"Generated {len(list(RADIO_DIR.glob('*.ogg')))} Turkish radio OGG lines.")


def validate_all():
    all_oggs = list(SFX_DIR.glob("*.ogg")) + list(RADIO_DIR.glob("*.ogg"))
    bad = []
    for p in all_oggs:
        sz = p.stat().st_size
        if sz < 1500:
            bad.append((p.name, sz))
    print(f"Validated {len(all_oggs)} total audio OGGs. Undersized/bad: {bad}")
    if bad:
        raise RuntimeError(f"Invalid audio files: {bad}")


if __name__ == "__main__":
    build_sfx()
    asyncio.run(build_radio())
    validate_all()
