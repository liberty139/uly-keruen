"""Генерирует всю музыку, эмбиент и звуковые эффекты игры с нуля (синтез, без чужих записей).
Запуск: python tools/make_audio.py  → assets/audio/*.wav
Музыка — авторская стилизация: щипковые «струны» (Karplus-Strong) в ритме «конского галопа» 6/8 и бурдон.
"""
import os, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def save(name, x, peak=0.85):
    x = np.asarray(x, dtype=np.float64)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    data = (x * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(name, f"{len(x)/SR:.1f}s")


def hz(n):  # midi -> Hz
    return 440.0 * 2 ** ((n - 69) / 12)


def pluck(f, dur, bright=0.5, decay=0.996):
    """Karplus-Strong: щипок струны (похоже на домбру)."""
    n = int(SR * dur)
    p = max(2, int(SR / f))
    buf = rng.uniform(-1, 1, p)
    # мягче атака — меньше «металла»
    buf = np.convolve(buf, np.ones(3) / 3, mode="same")
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % p]
        j = (i + 1) % p
        buf[i % p] = decay * 0.5 * (buf[i % p] + buf[j])
    env = np.minimum(1, np.arange(n) / (SR * 0.004))
    return out * env


def drum(dur=0.35, f0=95, f1=55, noise=0.25):
    n = int(SR * dur); t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t * 25)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t * 9)
    nz = rng.uniform(-1, 1, n) * np.exp(-t * 40) * noise
    return body + nz


def tone(f, dur, amp=1.0, kind="sine", a=0.01, r=0.1, f_end=None):
    n = int(SR * dur); t = np.arange(n) / SR
    if f_end is None:
        ph = 2 * np.pi * f * t
    else:
        ff = np.linspace(f, f_end, n); ph = 2 * np.pi * np.cumsum(ff) / SR
    if kind == "sine": w = np.sin(ph)
    elif kind == "tri": w = 2 / np.pi * np.arcsin(np.sin(ph))
    else: w = np.sign(np.sin(ph)) * 0.6
    env = np.ones(n)
    na = max(1, int(a * SR)); nr = max(1, int(r * SR))
    env[:na] = np.linspace(0, 1, na)
    if nr < n: env[-nr:] *= np.linspace(1, 0, nr)
    return w * env * amp


def mix_at(dst, src, t, gain=1.0):
    i = int(t * SR)
    if i >= len(dst): return
    j = min(len(dst), i + len(src))
    dst[i:j] += src[: j - i] * gain


def lowpass(x, a=0.1):
    y = np.zeros_like(x); acc = 0.0
    for i in range(len(x)):
        acc += a * (x[i] - acc); y[i] = acc
    return y


def loopify(x, fade=0.6):
    """Плавная склейка конца с началом для бесшовного повтора."""
    n = int(fade * SR)
    head = x[:n].copy(); tail = x[-n:].copy()
    k = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = tail * (1 - k) + head * k
    return x


def drone(f, dur, amp=0.12):
    n = int(SR * dur); t = np.arange(n) / SR
    w = np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * 2 * f * t + 0.3) + 0.15 * np.sin(2 * np.pi * 3 * f * t)
    lfo = 0.8 + 0.2 * np.sin(2 * np.pi * 0.11 * t)
    return w * lfo * amp


# ---------- музыка: город (галоп 6/8, ре-дорийский лад) ----------
def music_city():
    bpm = 132; beat = 60 / bpm; e = beat / 2  # восьмая
    bars = 16; bar = 6 * e
    dur = bars * bar + 0.6
    x = np.zeros(int(dur * SR))
    D = 50  # D3
    scale = [0, 2, 3, 5, 7, 9, 10, 12, 14, 15, 17]
    # мелодия: номера ступеней по восьмым (None — пауза), 4 фразы по 4 такта
    phr_a = [4, None, 4, 5, 4, 2,  3, None, 2, 1, 0, None,  4, None, 4, 6, 5, 4,  2, None, None, 1, 2, None]
    phr_b = [7, None, 6, 7, 6, 4,  5, None, 4, 3, 2, None,  4, 5, 6, 5, 4, 2,  1, None, None, 0, None, None]
    melody = phr_a + phr_b + phr_a + [7, None, 8, 7, 6, 4, 5, None, 4, 2, 4, None, 3, None, 2, 1, 2, None, 0, None, None, None, None, None]
    for i, s in enumerate(melody):
        if s is None: continue
        f = hz(D + 12 + scale[s])
        mix_at(x, pluck(f, 1.1), i * e, 0.55)
    # аккомпанемент: «домбровый» бой — бурдон кварта/квинта в ритме галопа (1 . 3 4 . 6)
    chords = [0, 0, 3, 4, 0, 0, 5, 4, 0, 0, 3, 4, 3, 4, 0, 0]
    for b in range(bars):
        root = D + scale[chords[b]]
        for k, g in [(0, 0.45), (2, 0.3), (3, 0.38), (5, 0.3)]:
            t0 = b * bar + k * e
            mix_at(x, pluck(hz(root), 0.5), t0, g)
            mix_at(x, pluck(hz(root + 7), 0.5), t0 + 0.008, g * 0.8)
    # барабан
    for b in range(bars):
        mix_at(x, drum(), b * bar, 0.5)
        mix_at(x, drum(0.2, 140, 90, 0.4), b * bar + 3 * e, 0.3)
        mix_at(x, drum(0.12, 220, 160, 0.6), b * bar + 5 * e, 0.15)
    x += drone(hz(D - 12), dur, 0.05)
    x = lowpass(x, 0.35)
    save("music_city.wav", loopify(x, 0.5), 0.8)


# ---------- музыка: дорога (медленно, широко) ----------
def music_travel():
    dur = 36.0
    x = np.zeros(int(dur * SR))
    D = 50
    x += drone(hz(D - 12), dur, 0.18) + drone(hz(D - 5), dur, 0.08)
    scale = [0, 2, 3, 5, 7, 9, 10, 12, 14, 15]
    seq = [4, 3, 2, 0, None, 2, 3, 4, 6, 5, 4, None, 7, 6, 4, 3, 2, None, 3, 2, 0, None, None, None]
    step = 1.45
    for i, s in enumerate(seq):
        if s is None: continue
        t0 = 0.6 + i * step
        mix_at(x, pluck(hz(D + 12 + scale[s]), 2.4), t0, 0.5)
        mix_at(x, pluck(hz(D + 12 + scale[s]), 1.0), t0 + step * 0.5, 0.18)
    # шаги каравана — мягкий глухой стук
    for i in range(int(dur / 0.9)):
        mix_at(x, drum(0.18, 70, 50, 0.1), i * 0.9, 0.18)
    x = lowpass(x, 0.25)
    save("music_travel.wav", loopify(x, 1.2), 0.75)


# ---------- музыка: финал (праздник) ----------
def music_final():
    bpm = 150; e = 60 / bpm / 2; bar = 6 * e; bars = 12
    dur = bars * bar + 0.8
    x = np.zeros(int(dur * SR))
    G = 55
    maj = [0, 2, 4, 5, 7, 9, 11, 12, 14, 16]
    mel = [7, None, 7, 8, 7, 5, 4, None, 5, 4, 2, None, 4, 4, 5, 7, 5, 4, 2, None, 1, 0, None, None]
    mel = mel * 2 + [9, None, 8, 7, 8, 9, 7, None, 5, 4, 5, None, 4, None, 2, 4, 2, 1, 0, None, None, None, None, None]
    for i, s in enumerate(mel):
        if s is None: continue
        mix_at(x, pluck(hz(G + 12 + maj[s]), 1.0), i * e, 0.55)
        mix_at(x, tone(hz(G + 24 + maj[s]), 0.18, 0.08, "tri", 0.005, 0.12), i * e, 1.0)
    chords = [0, 0, 3, 4] * 3
    for b in range(bars):
        root = G + maj[chords[b]]
        for k, g in [(0, 0.45), (2, 0.3), (3, 0.38), (5, 0.3)]:
            mix_at(x, pluck(hz(root), 0.45), b * bar + k * e, g)
            mix_at(x, pluck(hz(root + 7), 0.45), b * bar + k * e + 0.008, g * 0.8)
        mix_at(x, drum(), b * bar, 0.55)
        mix_at(x, drum(0.2, 140, 90, 0.4), b * bar + 3 * e, 0.35)
    x = lowpass(x, 0.4)
    save("music_final.wav", loopify(x, 0.5), 0.8)


# ---------- эмбиент ----------
def amb_bazaar():
    dur = 24.0; n = int(dur * SR); t = np.arange(n) / SR
    nz = rng.normal(0, 1, n)
    murmur = lowpass(nz, 0.06) - lowpass(nz, 0.008)
    murmur *= 0.7 + 0.3 * np.sin(2 * np.pi * 0.17 * t) * np.sin(2 * np.pi * 0.05 * t + 1)
    x = murmur * 2.0
    # «голоса»: короткие формантные слоги с плавающей высотой
    for _ in range(70):
        t0 = rng.uniform(0, dur - 1); d = rng.uniform(0.15, 0.45)
        f = rng.uniform(140, 260); m = int(d * SR); tt = np.arange(m) / SR
        ff = f * (1 + 0.15 * np.sin(2 * np.pi * rng.uniform(2, 5) * tt))
        ph = 2 * np.pi * np.cumsum(ff) / SR
        v = np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph)
        v *= np.sin(np.pi * tt / d) ** 2
        mix_at(x, lowpass(v, 0.15), t0, rng.uniform(0.04, 0.1))
    # звон кузницы и посуды
    for _ in range(14):
        t0 = rng.uniform(0, dur - 1)
        f = rng.choice([1850, 2200, 2650, 3100])
        mix_at(x, tone(f, 0.5, 1, "sine", 0.002, 0.45) * np.exp(-np.arange(int(0.5 * SR)) / SR * 9), t0, 0.06)
    save("amb_bazaar.wav", loopify(x, 1.0), 0.5)


def amb_wind():
    dur = 24.0; n = int(dur * SR); t = np.arange(n) / SR
    nz = rng.normal(0, 1, n)
    w = lowpass(nz, 0.03) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.07 * t) + 0.2 * np.sin(2 * np.pi * 0.21 * t + 2))
    x = w * 3
    # колокольчики каравана (қоңырау)
    for k in range(10):
        t0 = 1 + k * 2.3 + rng.uniform(-0.2, 0.2)
        for f, g in [(1320, 1), (1980, 0.5), (2640, 0.25)]:
            seg = tone(f, 0.9, g, "sine", 0.002, 0.85) * np.exp(-np.arange(int(0.9 * SR)) / SR * 5)
            mix_at(x, seg, t0, 0.05)
    save("amb_wind.wav", loopify(x, 1.0), 0.5)


# ---------- эффекты ----------
def coin(n_coins=3):
    x = np.zeros(int(0.5 * SR))
    for k in range(n_coins):
        t0 = k * 0.06 + rng.uniform(0, 0.015)
        for f, g in [(2400, 1), (3700, 0.5), (5100, 0.25)]:
            f2 = f * rng.uniform(0.95, 1.05)
            seg = tone(f2, 0.25, g, "sine", 0.001, 0.2) * np.exp(-np.arange(int(0.25 * SR)) / SR * 18)
            mix_at(x, seg, t0, 0.5)
    return x


def sfx():
    save("sfx_buy.wav", coin(2), 0.6)
    sell = coin(4); mix_at(sell, tone(880, 0.2, 0.2, "tri", 0.005, 0.15), 0.12)
    save("sfx_sell.wav", sell, 0.65)
    click = tone(1200, 0.05, 1, "sine", 0.001, 0.04) + rng.uniform(-1, 1, int(0.05 * SR)) * 0.15 * np.exp(-np.arange(int(0.05 * SR)) / SR * 80)
    save("sfx_click.wav", click, 0.4)
    page = lowpass(rng.uniform(-1, 1, int(0.22 * SR)), 0.3) * np.sin(np.pi * np.arange(int(0.22 * SR)) / (0.22 * SR)) ** 2
    save("sfx_open.wav", page, 0.45)
    nope = np.concatenate([tone(330, 0.12, 1, "tri", 0.005, 0.05), tone(247, 0.18, 1, "tri", 0.005, 0.1)])
    save("sfx_nope.wav", nope, 0.45)
    bell = np.zeros(int(1.6 * SR))
    for k, t0 in enumerate([0, 0.35, 0.7]):
        for f, g in [(1047, 1), (1568, 0.45), (2093, 0.3)]:
            mix_at(bell, tone(f * (1 - 0.02 * k), 0.9, g, "sine", 0.002, 0.85) * np.exp(-np.arange(int(0.9 * SR)) / SR * 4), t0, 0.4)
    save("sfx_depart.wav", bell, 0.6)
    arr = np.zeros(int(1.0 * SR))
    for i, n in enumerate([62, 66, 69, 74]):
        mix_at(arr, pluck(hz(n), 0.8), i * 0.09, 0.6)
    save("sfx_arrive.wav", arr, 0.6)
    ev = drum(0.6, 110, 50, 0.3)
    ev = np.concatenate([ev, np.zeros(int(0.1 * SR))]); ev2 = drum(0.6, 110, 50, 0.3)
    e = np.zeros(int(1.0 * SR)); mix_at(e, ev, 0, 1); mix_at(e, ev2, 0.22, 0.8)
    save("sfx_event.wav", e, 0.7)
    camel = tone(140, 0.6, 1, "saw", 0.05, 0.3, 90) * (1 + 0.5 * np.sin(2 * np.pi * 24 * np.arange(int(0.6 * SR)) / SR))
    save("sfx_camel.wav", lowpass(camel, 0.2), 0.5)
    grow = np.zeros(int(1.2 * SR))
    for i, n in enumerate([67, 71, 74, 79]):
        mix_at(grow, pluck(hz(n), 0.9), i * 0.11, 0.55)
        mix_at(grow, tone(hz(n + 12), 0.4, 0.1, "tri", 0.005, 0.3), i * 0.11, 1)
    save("sfx_grow.wav", grow, 0.6)
    info = np.zeros(int(0.8 * SR))
    mix_at(info, pluck(hz(74), 0.7), 0, 0.6); mix_at(info, pluck(hz(81), 0.7), 0.1, 0.5)
    save("sfx_info.wav", info, 0.5)
    tand = np.zeros(int(3.0 * SR))
    for i, n in enumerate([55, 59, 62, 67, 71, 74, 79]):
        mix_at(tand, pluck(hz(n), 1.6), i * 0.1, 0.5)
        mix_at(tand, tone(hz(n + 12), 1.2, 0.12, "tri", 0.01, 0.8), i * 0.1, 1)
    mix_at(tand, coin(8), 0.75, 0.6)
    mix_at(tand, drum(0.8), 0.7, 0.6)
    save("sfx_tandyr.wav", tand, 0.75)
    step = drum(0.08, 180, 120, 0.8)
    save("sfx_step.wav", lowpass(step, 0.3), 0.25)


if __name__ == "__main__":
    sfx()
    amb_bazaar(); amb_wind()
    music_city(); music_travel(); music_final()
