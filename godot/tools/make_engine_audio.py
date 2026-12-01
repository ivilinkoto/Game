"""CARGO STATE – звук на камиона (дизел, 6 цилиндъра в редица), синтезиран от нулата.

    python3 tools/make_engine_audio.py assets/audio

Двигател: безшевни цикли при 600/1000/1400/1800 об/мин, по два вида:
  on  – под товар (газ): силни горивни импулси, „тракане“ на дизела, турбо
  off – двигателна спирачка (без газ): слаби импулси, повече механичен шум
Всеки цикъл е цяло число работни цикли (2 оборота), а всички филтри са кръгови (FFT) –
затова краят съвпада с началото без щракване.
Еднократни звуци: старт, въздух от спирачките, въздух при смяна на предавка, удар.
Цикли: задна скорост (бипкане), търкаляне на гумите и вятър.
"""
import os
import sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_audio import fft_filter, write_wav, SR, reverb  # noqa: E402

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
os.makedirs(OUT, exist_ok=True)
CYL = 6
rng = np.random.default_rng(77)
# всеки цилиндър си има малко различен „почерк“ – това дава характерното неравномерно бучене
CYL_AMP = 1.0 + rng.uniform(-0.14, 0.14, CYL)
CYL_JIT = rng.uniform(-0.035, 0.035, CYL)            # дял от интервала между запалванията
CYL_SEED = rng.integers(0, 10 ** 6, CYL)


def shape(x, peaks, lo=None, hi=None):
    """Кръгов FFT филтър: резонанси (честота, ширина, усилване) + общ лентов филтър."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f) * 0.25
    for (fc, bw, gain) in peaks:
        g += gain / (1.0 + ((f - fc) / bw) ** 2)
    if lo:
        g *= 1.0 / (1.0 + (lo / np.maximum(f, 1.0)) ** 4)
    if hi:
        g *= 1.0 / (1.0 + (f / hi) ** 3)
    return np.fft.irfft(X * g, len(x))


def circ_conv(a, b):
    n = len(a)
    return np.fft.irfft(np.fft.rfft(a) * np.fft.rfft(b, n), n)


def engine_loop(rpm, load):
    cycle = 120.0 / rpm                       # 2 оборота
    cycles = max(4, int(round(1.6 / cycle)))
    n = int(round(cycles * cycle * SR))
    fire_dt = cycle / CYL
    t = np.arange(n) / SR
    # влакове от импулси: по един на запалване, с амплитуда и отместване според цилиндъра
    thump_train = np.zeros(n)
    knock_trains = [np.zeros(n) for _ in range(CYL)]
    for c in range(cycles):
        for k in range(CYL):
            pos = (c * cycle + (k + CYL_JIT[k]) * fire_dt) * SR
            i = int(pos) % n
            a = CYL_AMP[k]
            thump_train[i] += a
            knock_trains[k][i] += a
    # „бучене“ от изпускателната система: затихващ нискочестотен импулс
    kl = int(0.09 * SR)
    kt = np.arange(kl) / SR
    body_f = 55.0 + rpm * 0.012
    thump_k = (np.sin(2 * np.pi * body_f * kt) * np.exp(-kt * 38)
               + 0.6 * np.sin(2 * np.pi * body_f * 2.1 * kt) * np.exp(-kt * 55)
               + 0.35 * np.sin(2 * np.pi * body_f * 3.3 * kt + 1.0) * np.exp(-kt * 80))
    thump = circ_conv(thump_train, thump_k)
    # „тракане“ на дизела: кратки шумови удари, различни за всеки цилиндър
    knock = np.zeros(n)
    for k in range(CYL):
        r = np.random.default_rng(int(CYL_SEED[k]))
        bl = int(0.012 * SR)
        bt = np.arange(bl) / SR
        burst = r.standard_normal(bl) * np.exp(-bt * 420)
        knock += circ_conv(knock_trains[k], burst)
    knock = shape(knock, [(1800, 700, 1.2), (3200, 900, 0.7)], lo=700, hi=6000)
    # постоянен механичен шум (вериги, помпа), лекко модулиран от запалванията
    mech = shape(rng.standard_normal(n), [(900, 400, 0.8), (2400, 600, 0.5)], lo=300, hi=5000)
    env = circ_conv(thump_train, np.exp(-np.arange(int(fire_dt * SR)) / SR * 30))
    env = env / (np.max(env) + 1e-9)
    mech *= 0.55 + 0.45 * env
    # изпускателна система като цяло: резонанси на тръбата и шумозаглушителя
    exhaust = shape(thump + 0.25 * mech, [(85, 30, 1.6), (240, 70, 1.0), (620, 160, 0.5)], lo=28, hi=2500)

    if load == "on":
        sig = exhaust * 1.0 + knock * 0.16 + mech * 0.05
        # турбо: тънко свистене (честотата – цяло число периоди в цикъла)
        tf = round((1700 + rpm * 1.1) * n / SR) * SR / n
        sig += np.sin(2 * np.pi * tf * t) * 0.012 * (rpm / 1800.0) ** 2
        intake = shape(rng.standard_normal(n), [(1200, 600, 1.0)], lo=500, hi=4000) * 0.02 * (rpm / 1800.0)
        sig += intake
    else:
        sig = exhaust * 0.5 + knock * 0.04 + mech * 0.08
        sig += shape(rng.standard_normal(n), [(400, 200, 1.0)], lo=120, hi=1500) * 0.03      # „шумолене“ на изпускането
    sig = np.tanh(sig / (np.max(np.abs(sig)) + 1e-9) * 1.2)
    sig = shape(sig, [], hi=5000) / 0.25
    return sig, n


def one_shot_air(length, loud=1.0, hiss_hi=9000):
    """Въздух под налягане („пссст“): рязко начало, плавно затихване."""
    n = int(length * SR)
    t = np.arange(n) / SR
    v = fft_filter(rng.standard_normal(n), lo=1800, hi=hiss_hi)
    e = np.minimum(t / 0.008, 1.0) * np.exp(-t * (3.0 / length))
    pop = np.sin(2 * np.pi * 120 * t) * np.exp(-t * 60) * 0.5
    return (v * e + pop) * loud


def starter():
    """Стартер: въртене на тласъци, после двигателят „хваща“ и минава на празен ход."""
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    crank_end = 1.1
    # стартерът: бръмчене + компресия на цилиндрите (~3 удара/сек → ускоряват)
    whine = np.sin(2 * np.pi * (180 + 40 * t) * t) * 0.15 + fft_filter(rng.standard_normal(n), lo=600, hi=3000) * 0.05
    comp_f = 4.0 + 6.0 * np.clip(t / crank_end, 0, 1)
    comp = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(comp_f) / SR) ** 8
    out += whine * comp * (t < crank_end + 0.1)
    # хваща: празният ход, засилен в началото
    idle, m = engine_loop(600, "on")
    reps = int(np.ceil(n / m)) + 1
    idle_long = np.tile(idle, reps)[:n]
    rev = np.clip((t - crank_end) / 0.15, 0, 1) * (1.0 + 0.8 * np.exp(-np.maximum(t - crank_end, 0) * 2.5))
    # кратко „форсиране“ при запалването – по-високи обороти
    out += idle_long * rev * 0.7
    out *= np.minimum(1.0, (n - np.arange(n)) / (0.25 * SR))
    return out


def impact():
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    thud = np.sin(2 * np.pi * (70 + 60 * np.exp(-t * 30)) * t) * np.exp(-t * 14)
    metal = np.zeros(n)
    for f, d in ((420, 9), (1130, 12), (1780, 16), (2650, 20)):
        metal += np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t * d) * 0.25
    crunch = fft_filter(rng.standard_normal(n), lo=500, hi=6000) * np.exp(-t * 25) * 0.6
    return reverb(thud + metal + crunch, 0.8, 0.2, seed=21)[:n]


def reverse_beep():
    """Задна скорост: бип 0.5 с / пауза 0.5 с (цикъл 1 с)."""
    n = SR
    t = np.arange(n) / SR
    f = 1150.0
    v = np.sign(np.sin(2 * np.pi * f * t)) * 0.4 + np.sin(2 * np.pi * f * t) * 0.6
    v = fft_filter(v, hi=5000)
    gate = ((t > 0.02) & (t < 0.5)).astype(float)
    gate = np.convolve(gate, np.ones(80) / 80, mode="same")
    return v * gate * 0.6


def road_loop():
    """Търкаляне на гумите по асфалт и вятър (безшевен шум)."""
    n = int(3.0 * SR)
    tire = shape(rng.standard_normal(n), [(180, 120, 1.4), (700, 300, 0.6)], lo=50, hi=2500)
    wind = shape(rng.standard_normal(n), [(500, 400, 0.5)], lo=200, hi=3500)
    l = tire / np.max(np.abs(tire)) * 0.8 + wind / np.max(np.abs(wind)) * 0.35
    return l / np.max(np.abs(l))


def horn_loop():
    """Въздушен клаксон: два тона (ре диез и фа диез), богати на хармоници, „медни“.
    Честотите са закръглени до цяло число периоди в цикъла – безшевен."""
    n = int(1.0 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f0, amp in ((311.1, 1.0), (370.0, 0.85), (155.6, 0.35)):
        f = round(f0 * n / SR) * SR / n
        for k in range(1, 22):
            fk = f * k
            if fk > 9000:
                break
            a = amp / k ** 0.9 / (1.0 + (fk / 2200.0) ** 2)
            out += a * np.sin(2 * np.pi * fk * t + k * 0.7)
    out = shape(out, [(900, 300, 1.2), (2300, 500, 0.8)], lo=120, hi=6000)
    out = np.tanh(out / np.max(np.abs(out)) * 2.2)
    out += shape(rng.standard_normal(n), [(3000, 1500, 1.0)], lo=1500, hi=8000) * 0.03       # въздухът
    return out


def relay(click_hi):
    """Релето на мигачите: кратко сухо щракане (tick – по-високо, tock – по-ниско)."""
    n = int(0.06 * SR)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * (2600 if click_hi else 1700) * t) * np.exp(-t * 260)
    snap = fft_filter(rng.standard_normal(n), lo=2500, hi=9000) * np.exp(-t * 700)
    thump = np.sin(2 * np.pi * 180 * t) * np.exp(-t * 120) * 0.4
    return body * 0.6 + snap * 0.8 + thump


if __name__ == "__main__":
    for rpm in (600, 1000, 1400, 1800):
        for load in ("on", "off"):
            sig, n = engine_loop(rpm, load)
            sig = sig / np.max(np.abs(sig)) * 0.85
            write_wav(os.path.join(OUT, "engine_%d_%s.wav" % (rpm, load)), sig)
            print("двигател %d об/мин (%s): %.2f с" % (rpm, load, n / SR))
    for name, sig in (("air_brake", one_shot_air(1.3, 1.0)), ("air_shift", one_shot_air(0.35, 0.6, 7000)),
                      ("starter", starter()), ("impact", impact()), ("reverse_beep", reverse_beep()),
                      ("road", road_loop()), ("horn", horn_loop()), ("blink_tick", relay(True)),
                      ("blink_tock", relay(False))):
        sig = sig / np.max(np.abs(sig)) * 0.85
        write_wav(os.path.join(OUT, "truck_%s.wav" % name), sig)
        print("звук:", name)
