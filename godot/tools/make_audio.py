"""CARGO STATE – музика и звуци, синтезирани от нулата (собствени, без чужди записи).

    python3 tools/make_audio.py assets/audio

Музика: „Night Drive“ – синтуейв, ла минор, 100 удара/мин, 64 такта (~2,5 мин), безшевен цикъл.
  Акорди Am–F–C–G; пад от разстроени „суперсо“ тонове, октавен бас, арпеджио с ехо,
  барабани (бас-барабан, малък барабан с дълъг отзвук, чинели) и мелодия.
Звуци: click, tab, start, whoosh, notify.
Всичко е адитивен синтез (сбор от хармоници) – филтрите са „вградени“ в броя и силата на хармониците.
"""
import os
import sys
import subprocess
import wave
import numpy as np

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(2026)

BPM = 100.0
BEAT = 60.0 / BPM
BAR = BEAT * 4
BARS = 64
LOOP_BAR = 8                # от тук се повтаря (играта задава loop_offset = 8 такта)


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def env_adsr(n, a, d, s, r, sus_len=None):
    """Обвивка с дължина n отчета: атака, спад, ниво на задържане, отзвук (в секунди)."""
    t = np.arange(n) / SR
    a = max(a, 1e-4)
    sus_len = (n / SR - r) if sus_len is None else sus_len
    e = np.where(t < a, t / a, 1.0)
    dec = np.clip((t - a) / max(d, 1e-4), 0, 1)
    e = np.where(t >= a, 1.0 - (1.0 - s) * dec, e)
    rel = np.clip((t - sus_len) / max(r, 1e-4), 0, 1)
    return e * (1.0 - rel)


def additive(freq, n, harmonics, bright, odd_only=False, detune_cents=0.0, phase=None, vib=0.0, vib_rate=5.5):
    """Трион/квадрат чрез сбор от хармоници; bright – честота (Hz), над която хармониците отслабват."""
    t = np.arange(n) / SR
    f = freq * 2 ** (detune_cents / 1200.0)
    inst = f * (1.0 + vib * np.sin(2 * np.pi * vib_rate * t) * np.clip(t / 0.4, 0, 1))
    ph = 2 * np.pi * np.cumsum(inst) / SR
    if phase is not None:
        ph = ph + phase
    out = np.zeros(n)
    for k in range(1, harmonics + 1):
        if odd_only and k % 2 == 0:
            continue
        fk = f * k
        if fk > SR * 0.45:
            break
        amp = (1.0 / k) / (1.0 + (fk / bright) ** 2)       # спад като нискочестотен филтър
        out += amp * np.sin(k * ph)
    return out


def fft_filter(x, lo=None, hi=None):
    """Филтър чрез FFT: пропуска честотите между lo и hi (Hz) с меки краища."""
    X = np.fft.rfft(x)
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(fr)
    if lo:
        g *= 1.0 / (1.0 + (lo / np.maximum(fr, 1.0)) ** 4)
    if hi:
        g *= 1.0 / (1.0 + (fr / hi) ** 4)
    return np.fft.irfft(X * g, len(x))


def reverb(x, seconds=2.2, mix=0.25, seed=1, predelay=0.02):
    """Отзвук: сгъване с експоненциално затихващ шум (FFT), стерео се прави от два различни шума."""
    n = int(seconds * SR)
    r = np.random.default_rng(seed)
    ir = r.standard_normal(n) * np.exp(-np.arange(n) / SR * (6.9 / seconds))
    ir = fft_filter(ir, lo=180, hi=7000)
    ir = np.concatenate([np.zeros(int(predelay * SR)), ir])
    ir /= np.sqrt(np.sum(ir ** 2))
    size = 1 << int(np.ceil(np.log2(len(x) + len(ir))))
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[: len(x) + len(ir)]
    out = np.zeros(len(y))
    out[: len(x)] += x * (1.0 - mix)
    out += y * mix
    return out


def add(buf, sig, start):
    i = int(round(start * SR))
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i]


def write_wav(path, stereo):
    s = np.clip(stereo, -1, 1)
    data = (s * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(2 if s.ndim == 2 else 1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


# ============================================================ музика

CHORDS = [
    [57, 60, 64, 69, 72],     # Am
    [53, 57, 60, 65, 69],     # F
    [55, 60, 64, 67, 72],     # C
    [55, 59, 62, 67, 71],     # G
]
ROOTS = [33, 29, 36, 31]
# мелодия: (такт в 8-тактовата фраза, удар, дължина в удари, MIDI)
LEAD = [
    (0, 0, 1.5, 76), (0, 1.5, 0.5, 74), (0, 2, 1, 72), (0, 3, 1, 74),
    (1, 0, 3, 69), (1, 3, 1, 72),
    (2, 0, 1.5, 79), (2, 1.5, 0.5, 76), (2, 2, 1, 74), (2, 3, 1, 72),
    (3, 0, 2, 74), (3, 2, 1, 71), (3, 3, 1, 74),
    (4, 0, 1.5, 76), (4, 1.5, 0.5, 79), (4, 2, 1, 81), (4, 3, 1, 79),
    (5, 0, 1.5, 77), (5, 1.5, 0.5, 76), (5, 2, 2, 72),
    (6, 0, 1, 76), (6, 1, 1, 74), (6, 2, 1, 72), (6, 3, 1, 67),
    (7, 0, 2, 71), (7, 2, 1, 74), (7, 3, 1, 71),
]

cache = {}


def pad_chord(ci, bright):
    key = ("pad", ci, bright)
    if key not in cache:
        n = int((BAR + 1.2) * SR)
        L = np.zeros(n)
        R = np.zeros(n)
        for m in CHORDS[ci]:
            f = mtof(m)
            for det, side in ((-9, 0), (9, 1), (-3, 1), (4, 0)):
                v = additive(f, n, 40, bright, detune_cents=det, phase=rng.uniform(0, 6.28))
                (L if side == 0 else R)[:] += v
        e = env_adsr(n, 0.35, 0.6, 0.8, 1.1, sus_len=BAR)
        cache[key] = (L * e * 0.075, R * e * 0.075)
    return cache[key]


def bass_note(m, bright=900):
    key = ("bass", m, bright)
    if key not in cache:
        n = int(BEAT * 0.5 * SR)
        v = additive(mtof(m), n, 30, bright) + 0.6 * np.sin(2 * np.pi * mtof(m) * np.arange(n) / SR)
        e = env_adsr(n, 0.004, 0.18, 0.55, 0.05)
        cache[key] = v * e * 0.15
    return cache[key]


def arp_note(m):
    key = ("arp", m)
    if key not in cache:
        n = int(0.32 * SR)
        v = additive(mtof(m), n, 14, 3200, odd_only=True)
        e = env_adsr(n, 0.003, 0.16, 0.0, 0.05)
        cache[key] = v * e * 0.21
    return cache[key]


def lead_note(m, beats):
    key = ("lead", m, beats)
    if key not in cache:
        n = int((beats * BEAT + 0.25) * SR)
        v = additive(mtof(m), n, 18, 2600, odd_only=True, vib=0.006) * 0.6
        v += additive(mtof(m), n, 24, 2000, detune_cents=7) * 0.5
        e = env_adsr(n, 0.02, 0.3, 0.7, 0.22, sus_len=beats * BEAT * 0.95)
        cache[key] = v * e * 0.19
    return cache[key]


def kick():
    if "kick" not in cache:
        n = int(0.45 * SR)
        t = np.arange(n) / SR
        f = 45 + 110 * np.exp(-t * 28)
        ph = 2 * np.pi * np.cumsum(f) / SR
        v = np.sin(ph) * np.exp(-t * 7.5)
        click = rng.standard_normal(n) * np.exp(-t * 300) * 0.25
        cache["kick"] = np.tanh((v + click) * 1.6) * 0.4
    return cache["kick"]


def snare():
    if "snare" not in cache:
        n = int(0.5 * SR)
        t = np.arange(n) / SR
        noise = fft_filter(rng.standard_normal(n), lo=900, hi=9000) * np.exp(-t * 13)
        tone = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 25)
        cache["snare"] = (noise * 0.5 + tone * 0.4) * 0.45
    return cache["snare"]


def hat(open_=False):
    key = "hat%d" % open_
    if key not in cache:
        n = int((0.35 if open_ else 0.08) * SR)
        t = np.arange(n) / SR
        v = fft_filter(rng.standard_normal(n), lo=7000) * np.exp(-t * (9 if open_ else 60))
        cache[key] = v * (0.12 if open_ else 0.09)
    return cache[key]


def music():
    total = BARS * BAR
    n = int((total + 4.0) * SR)
    padL, padR = np.zeros(n), np.zeros(n)
    bass = np.zeros(n)
    arpL, arpR = np.zeros(n), np.zeros(n)
    lead = np.zeros(n)
    drums = np.zeros(n)
    snare_bus = np.zeros(n)
    fx = np.zeros(n)

    for bar in range(BARS):
        t0 = bar * BAR
        ci = bar % 4
        intro = bar < 8
        brk = 40 <= bar < 48
        # пад: в началото тъмен, „отваря се“
        bright = 700 + 300 * min(bar, 8) if intro else (1400 if brk else 2600)
        bright = int(round(bright / 100.0) * 100)
        l, r = pad_chord(ci, bright)
        add(padL, l, t0)
        add(padR, r, t0)
        # бас: осмини, октави
        if 8 <= bar and not brk:
            for k in range(8):
                m = ROOTS[ci] + (12 if k % 2 else 0)
                add(bass, bass_note(m), t0 + k * BEAT * 0.5)
        elif brk:
            for k in range(2):
                add(bass, bass_note(ROOTS[ci], 400) * 1.2, t0 + k * BEAT * 2)
        # арпеджио: шестнайсетини, нагоре-надолу по акорда
        if bar >= 4:
            notes = CHORDS[ci][:4]
            pattern = [0, 1, 2, 3, 2, 1, 2, 3] * 2
            for k in range(16):
                m = notes[pattern[k]] + 12 + (12 if bar >= 48 and k % 4 == 3 else 0)
                vel = 0.55 if bar < 8 else (0.8 if k % 4 == 0 else 0.6)
                s = arp_note(m) * vel
                add(arpL, s * (1.0 if k % 2 == 0 else 0.55), t0 + k * BEAT * 0.25)
                add(arpR, s * (0.55 if k % 2 == 0 else 1.0), t0 + k * BEAT * 0.25)
        # мелодия
        if 24 <= bar < 40 or 48 <= bar < 64 or brk:
            phrase_bar = (bar - 24) % 8 if bar < 40 else (bar - 40) % 8
            for (pb, beat, dur, m) in LEAD:
                if pb == phrase_bar:
                    add(lead, lead_note(m, dur) * (0.6 if brk else 1.0), t0 + beat * BEAT)
        # барабани
        if 8 <= bar and not brk:
            for b in range(4):
                if b in (0, 2) or (bar >= 24 and b == 3 and bar % 2 == 1):
                    add(drums, kick(), t0 + b * BEAT)
                if b in (1, 3):
                    add(snare_bus, snare(), t0 + b * BEAT)
                for h in range(2):
                    add(drums, hat(open_=(h == 1 and bar >= 24)), t0 + b * BEAT + h * BEAT * 0.5)
            if bar % 8 == 7:      # завъртане преди новата фраза
                for k in range(4):
                    add(snare_bus, snare() * (0.4 + 0.15 * k), t0 + 3 * BEAT + k * BEAT * 0.25)
        # шумов „подем“ преди влизането на барабаните
        if bar in (6, 7, 46, 47):
            seg_n = int(BAR * SR)
            tt = np.arange(seg_n) / SR
            prog = ((bar % 2) * BAR + tt) / (2 * BAR)
            sw = fft_filter(rng.standard_normal(seg_n), lo=600 + 3000 * prog.mean(), hi=8000) * prog ** 2 * 0.08
            add(fx, sw, t0)

    # ехо на арпеджиото (пинг-понг, точка-осмина)
    d = int(BEAT * 0.75 * SR)
    dryL, dryR = arpL.copy(), arpR.copy()
    for k in range(1, 4):
        g = 0.38 ** k
        a, b = (dryR, dryL) if k % 2 else (dryL, dryR)     # нечетните ехота – в другия канал
        arpL[d * k:] += a[:-d * k] * g
        arpR[d * k:] += b[:-d * k] * g
    # отзвук
    snare_bus = reverb(snare_bus, 1.6, 0.45, seed=3)[:n]
    lead_l = reverb(lead, 2.4, 0.35, seed=4)[:n]
    lead_r = reverb(lead, 2.4, 0.35, seed=5)[:n]
    pad_l = reverb(padL, 3.0, 0.3, seed=6)[:n]
    pad_r = reverb(padR, 3.0, 0.3, seed=7)[:n]
    arp_l = reverb(arpL, 1.8, 0.25, seed=8)[:n]
    arp_r = reverb(arpR, 1.8, 0.25, seed=9)[:n]

    # „помпане“ (sidechain): падът и арпеджиото се свиват при всеки бас-барабан
    t = np.arange(n) / SR
    phase = (t % (BEAT * 2)) / (BEAT * 2)
    beat_phase = (t % BEAT) / BEAT
    duck = 1.0 - 0.35 * np.exp(-beat_phase * 6.0)
    active = ((t >= 8 * BAR) & ~((t >= 40 * BAR) & (t < 48 * BAR))).astype(float)
    duck = 1.0 - (1.0 - duck) * active
    _ = phase

    L = (pad_l * duck + arp_l * duck * 0.9 + bass + drums + snare_bus + lead_l + fx)
    R = (pad_r * duck + arp_r * duck * 0.9 + bass + drums + snare_bus + lead_r + fx)
    mix = np.stack([L, R], axis=1)
    # безшевен цикъл: въведението звучи веднъж, после се върти от такт LOOP_BAR;
    # опашката след последния такт се добавя там, където започва цикълът
    loop_n = int(total * SR)
    ls = int(LOOP_BAR * BAR * SR)
    tail = mix[loop_n:]
    mix = mix[:loop_n].copy()
    mix[ls: ls + len(tail)] += tail
    # мастеринг: леко компресиране и нормализиране
    mix = np.tanh(mix * 1.1) / np.tanh(1.1)
    mix /= np.max(np.abs(mix)) * 1.08
    return mix


# ============================================================ звуци

def ui_click():
    n = int(0.07 * SR)
    t = np.arange(n) / SR
    f = 1500 * np.exp(-t * 20) + 700
    v = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 70)
    v += fft_filter(rng.standard_normal(n), lo=3000) * np.exp(-t * 400) * 0.3
    return v * 0.5


def ui_tab():
    out = np.zeros(int(0.25 * SR))
    for i, m in enumerate((88, 93)):
        n = int(0.16 * SR)
        t = np.arange(n) / SR
        v = additive(mtof(m), n, 5, 3000, odd_only=True) * np.exp(-t * 28)
        add(out, v * 0.35, i * 0.06)
    return out


def ui_start():
    n = int(2.2 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    # шум, който се „издига“
    sw_n = int(0.7 * SR)
    st = np.arange(sw_n) / SR
    noise = rng.standard_normal(sw_n)
    chunks = 14
    sw = np.zeros(sw_n)
    for c in range(chunks):
        a, b = c * sw_n // chunks, (c + 1) * sw_n // chunks
        lo = 400 + 5000 * (c / chunks) ** 1.5
        seg = fft_filter(noise, lo=lo, hi=lo * 3)[a:b]
        sw[a:b] = seg
    sw *= (st / 0.7) ** 2 * 0.35
    add(out, sw, 0.0)
    # акорд (Am add9) – като в музиката
    for m in (57, 64, 69, 71, 72, 76):
        cn = int(1.5 * SR)
        e = env_adsr(cn, 0.005, 0.5, 0.35, 0.8, sus_len=0.5)
        add(out, additive(mtof(m), cn, 24, 3500, detune_cents=rng.uniform(-6, 6)) * e * 0.09, 0.68)
    add(out, kick() * 0.9, 0.68)
    out = reverb(out, 2.0, 0.3, seed=11)[:n]
    return out * np.minimum(1.0, (n - np.arange(n)) / (0.3 * SR))


def ui_whoosh():
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    v = fft_filter(rng.standard_normal(n), lo=500, hi=2500)
    e = np.sin(np.pi * np.clip(t / 0.9, 0, 1)) ** 2
    return v * e * 0.12


def ui_notify():
    n = int(1.0 * SR)
    out = np.zeros(n)
    for i, m in enumerate((84, 91)):
        cn = int(0.8 * SR)
        t = np.arange(cn) / SR
        f = mtof(m)
        bell = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 9)
                + 0.2 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t * 16))
        add(out, bell * np.exp(-t * 5.5) * 0.22, i * 0.11)
    return reverb(out, 1.2, 0.25, seed=12)[:n]


if __name__ == "__main__":
    for name, fn in (("click", ui_click), ("tab", ui_tab), ("start", ui_start), ("whoosh", ui_whoosh), ("notify", ui_notify)):
        v = fn()
        v = v / max(np.max(np.abs(v)), 1e-6) * 0.8
        write_wav(os.path.join(OUT, "ui_%s.wav" % name), np.stack([v, v], axis=1))
        print("звук:", name)
    m = music()
    tmp = os.path.join(OUT, "_music.wav")
    write_wav(tmp, m)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(OUT, "music_menu.ogg")], check=True)
    os.remove(tmp)
    print("музика: %.1f с" % (len(m) / SR))
