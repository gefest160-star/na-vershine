# -*- coding: utf-8 -*-
"""Музыка для ветки «Месть» — синтез без сэмплов (numpy).

    tools/.venv/Scripts/python tools/gen_music.py           # обе темы
    tools/.venv/Scripts/python tools/gen_music.py revenge   # только одну

revenge.ogg  — эпичная тема перестрелки: ре минор, 120 ударов, барабаны-тайко, струнное остинато, медь, хор.
epilogue.ogg — эпилог «Сентябрь»: соль мажор, мягкое фортепиано, тёплые струнные, колокольчики.
"""
import os
import sys

import numpy as np
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "audio", "music")
SR = 44100
RNG = np.random.default_rng(7)


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def n(name):
    """'D3', 'Bb2', 'F#4' -> номер MIDI."""
    base = NOTE[name[0]]
    rest = name[1:]
    if rest.startswith("#"):
        base += 1
        rest = rest[1:]
    elif rest.startswith("b"):
        base -= 1
        rest = rest[1:]
    return base + 12 * (int(rest) + 1)


def fit(e, ln):
    if len(e) >= ln:
        return e[:ln]
    return np.concatenate([e, np.zeros(ln - len(e))])


def env_adsr(length, a, d, s, r, sr=SR):
    total = int(length * sr)
    na, nd, nr = int(a * sr), int(d * sr), int(r * sr)
    e = np.full(total + nr, s, dtype=np.float64)
    if na > 0:
        e[:na] = np.linspace(0, 1, na)
    if nd > 0:
        e[na:na + nd] = np.linspace(1, s, nd)
    e[total:] = np.linspace(s, 0, nr) if nr > 0 else 0
    return e


def lp(x, cutoff):
    """Надёжный однополюсный НЧ-фильтр через scipy-free рекурсию блоками."""
    a = float(np.exp(-2.0 * np.pi * cutoff / SR))
    b = 1.0 - a
    out = np.empty_like(x)
    prev = 0.0
    # блок такой, чтобы a^(-блок) не переполнялось при высоких частотах среза
    blk = int(max(8, min(1024, 280.0 / max(1e-6, -np.log(a)))))
    for s0 in range(0, len(x), blk):
        seg = x[s0:s0 + blk]
        k = np.arange(1, len(seg) + 1)
        pw = a ** k
        # y[i] = a^(i+1)*prev + sum_{j<=i} a^(i-j) * b * x[j]
        c = np.cumsum(seg * b * (a ** (-(k - 1))))
        y = pw * prev + (a ** (k - 1)) * c
        out[s0:s0 + len(seg)] = y
        prev = y[-1]
    return out


def saw(f, t, detune=(0.0,)):
    out = np.zeros_like(t)
    for dt in detune:
        ff = f * (1.0 + dt)
        ph = (t * ff + RNG.random()) % 1.0
        out += 2.0 * ph - 1.0
    return out / len(detune)


def tri(f, t):
    ph = (t * f) % 1.0
    return 4.0 * np.abs(ph - 0.5) - 1.0


def place(buf, x, start_s, gain=1.0, pan=0.0):
    i = int(start_s * SR)
    if i >= buf.shape[0]:
        return
    j = min(buf.shape[0], i + len(x))
    seg = x[:j - i] * gain
    lg = np.cos((pan + 1.0) * np.pi / 4.0)
    rg = np.sin((pan + 1.0) * np.pi / 4.0)
    buf[i:j, 0] += seg * lg * 1.41
    buf[i:j, 1] += seg * rg * 1.41


def reverb(buf, seconds=2.2, mix=0.25, tone=5000.0):
    """Свёртка с синтетическим откликом зала (затухающий шум)."""
    ln = int(seconds * SR)
    t = np.arange(ln) / SR
    out = buf.copy()
    nfft = 1
    while nfft < buf.shape[0] + ln:
        nfft *= 2
    for ch in range(2):
        ir = RNG.standard_normal(ln) * np.exp(-t * 6.9 / seconds)
        ir = lp(ir, tone)
        ir[: int(0.012 * SR)] *= np.linspace(0, 1, int(0.012 * SR))
        ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
        wet = np.fft.irfft(np.fft.rfft(buf[:, ch], nfft) * np.fft.rfft(ir, nfft), nfft)[: buf.shape[0]]
        out[:, ch] = buf[:, ch] * (1.0 - mix * 0.5) + wet * mix
    return out


def master(buf, peak=0.9):
    buf = np.tanh(buf * 1.2) / np.tanh(1.2)
    m = np.max(np.abs(buf)) + 1e-9
    return buf * (peak / m)


def write(name, buf):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".ogg")
    data = buf.astype(np.float32)
    with sf.SoundFile(path, "w", samplerate=SR, channels=2, format="OGG", subtype="VORBIS") as fh:
        for i in range(0, len(data), SR // 4):
            fh.write(data[i:i + SR // 4])
    print("записано:", path, "%.1f c" % (len(data) / SR))


# ============================ ИНСТРУМЕНТЫ ============================

def taiko(strength=1.0):
    ln = 0.9
    t = np.arange(int(ln * SR)) / SR
    f = 46.0 + 70.0 * np.exp(-t * 28.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t * 5.5)
    click = lp(RNG.standard_normal(len(t)), 1800.0) * np.exp(-t * 60.0) * 0.6
    return (body + click) * strength


def snare(strength=1.0):
    ln = 0.35
    t = np.arange(int(ln * SR)) / SR
    noise = RNG.standard_normal(len(t))
    noise = noise - lp(noise, 900.0)
    tone = np.sin(2 * np.pi * 190.0 * t) * np.exp(-t * 30.0)
    return (lp(noise, 6000.0) * np.exp(-t * 16.0) * 0.8 + tone * 0.5) * strength


def string_note(midi, ln, bright=2600.0, vel=1.0):
    t = np.arange(int((ln + 0.12) * SR)) / SR
    f = hz(midi) * (1.0 + 0.003 * np.sin(2 * np.pi * 5.2 * t))
    x = saw(f, t, (-0.004, 0.0, 0.005))
    x = lp(x, bright)
    e = fit(env_adsr(ln, 0.012, 0.08, 0.7, 0.1), len(t))
    return x * e * vel


def brass(midi, ln, vel=1.0):
    t = np.arange(int((ln + 0.4) * SR)) / SR
    f = hz(midi)
    x = saw(f, t, (-0.003, 0.003)) + 0.4 * saw(f * 0.5, t)
    swell = fit(env_adsr(ln, 0.18, 0.3, 0.85, 0.4), len(t))
    cut = 600.0 + 2200.0 * swell
    # фильтр «открывается» на атаке: две полосы, смешанные по огибающей
    x = lp(x, 900.0) * (1.0 - swell * 0.6) + lp(x, 2600.0) * swell * 0.6
    _ = cut
    return x * swell * vel


def choir(midi, ln, vel=1.0):
    t = np.arange(int((ln + 0.8) * SR)) / SR
    f = hz(midi) * (1.0 + 0.004 * np.sin(2 * np.pi * 4.8 * t + RNG.random() * 6))
    x = tri(f, t) * 0.6 + np.sin(2 * np.pi * f * 2 * t) * 0.25 + np.sin(2 * np.pi * f * 3 * t) * 0.12
    x = lp(x, 1800.0)
    e = fit(env_adsr(ln, 0.5, 0.3, 0.9, 0.8), len(t))
    return x * e * vel


def piano(midi, ln, vel=1.0):
    t = np.arange(int((ln + 1.6) * SR)) / SR
    f = hz(midi)
    x = np.zeros_like(t)
    for k, amp in enumerate([1.0, 0.55, 0.32, 0.18, 0.1, 0.06], start=1):
        fk = f * k * (1.0 + 0.0004 * k * k)
        x += amp * np.sin(2 * np.pi * fk * t) * np.exp(-t * (1.6 + k * 0.9))
    hammer = lp(RNG.standard_normal(len(t)), 3000.0) * np.exp(-t * 90.0) * 0.08
    e = np.ones_like(t)
    rel = int(ln * SR)
    if rel < len(t):
        e[rel:] = np.exp(-np.arange(len(t) - rel) / SR * 6.0)
    att = int(0.004 * SR)
    e[:att] *= np.linspace(0, 1, att)
    return (x + hammer) * e * vel


def bell(midi, vel=1.0):
    t = np.arange(int(2.5 * SR)) / SR
    f = hz(midi)
    x = (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 3)
         + 0.2 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t * 6))
    return x * np.exp(-t * 1.6) * vel


def pad(midis, ln, vel=1.0, cut=1400.0):
    t = np.arange(int((ln + 1.2) * SR)) / SR
    x = np.zeros_like(t)
    for m in midis:
        x += saw(hz(m), t, (-0.006, 0.0, 0.006))
    x = lp(x / len(midis), cut)
    e = fit(env_adsr(ln, 0.9, 0.4, 0.85, 1.2), len(t))
    return x * e * vel


# ============================ «МЕСТЬ» ============================

def revenge():
    bpm = 120.0
    beat = 60.0 / bpm
    bar = beat * 4
    bars = 48
    total = bars * bar + 3.0
    buf = np.zeros((int(total * SR), 2))
    # аккорды по два такта: Dm — Bb — F — C (i–VI–III–VII), затем Dm — Gm — Bb — A
    prog_a = [("D", ["D2", "A2", "D3", "F3"]), ("Bb", ["Bb1", "F2", "Bb2", "D3"]), ("F", ["F1", "C2", "F2", "A2"]), ("C", ["C2", "G2", "C3", "E3"])]
    prog_b = [("D", ["D2", "A2", "D3", "F3"]), ("G", ["G1", "D2", "G2", "Bb2"]), ("Bb", ["Bb1", "F2", "Bb2", "D3"]), ("A", ["A1", "E2", "A2", "C#3"])]
    tk = taiko()
    tk_soft = taiko(0.55)
    sn = snare()
    for b in range(bars):
        t0 = b * bar
        section = 0 if b < 8 else (1 if b < 24 else (2 if b < 40 else 3))
        prog = prog_a if (b // 8) % 2 == 0 else prog_b
        chord = prog[(b // 2) % 4]
        root = n(chord[1][0])
        # барабаны: «бум . бум-бум . бум . .»
        pattern = [0, 1.5, 2, 3] if section > 0 else [0, 2]
        for p in pattern:
            place(buf, tk if p in (0, 2) else tk_soft, t0 + p * beat, 0.9, -0.15)
        if section >= 2:
            for p in (1, 3):
                place(buf, sn, t0 + p * beat, 0.35, 0.2)
            if b % 4 == 3:
                for k in range(4):
                    place(buf, tk_soft, t0 + (3 + k * 0.25) * beat, 0.6, 0.1)
        # струнное остинато шестнадцатыми: корень — квинта — октава
        osti = [0, 7, 12, 7, 0, 7, 12, 15] if chord[0] in ("D", "G", "A") else [0, 7, 12, 7, 0, 7, 12, 14]
        for s in range(16):
            m = root + 12 + osti[s % 8]
            vel = 0.55 + (0.25 if s % 4 == 0 else 0.0)
            place(buf, string_note(m, beat / 4 * 0.85, 2200.0 + section * 600.0, vel), t0 + s * beat / 4, 0.32, -0.35 + (s % 2) * 0.7)
        # медь: длинные аккорды с раздуванием
        if section >= 1 and b % 2 == 0:
            for m in chord[1][1:]:
                place(buf, brass(n(m) + 12, bar * 2 * 0.95, 0.9), t0, 0.16, RNG.uniform(-0.3, 0.3))
        # хор в кульминации
        if section >= 2 and b % 2 == 0:
            for m in chord[1][2:]:
                place(buf, choir(n(m) + 24, bar * 2 * 0.95), t0, 0.12, RNG.uniform(-0.5, 0.5))
    # героическая тема меди (секции 2–3): ре — ля — фа — соль — ля . до — си-бемоль — ля
    theme = [("D4", 1.0), ("A4", 1.0), ("F4", 0.5), ("G4", 0.5), ("A4", 1.0), ("C5", 1.5), ("Bb4", 0.5), ("A4", 2.0),
             ("G4", 1.0), ("F4", 1.0), ("E4", 0.5), ("F4", 0.5), ("G4", 1.0), ("A4", 4.0)]
    for rep in range(4):
        t = (24 + rep * 4) * bar
        for name, dur in theme:
            if t > (bars - 0.5) * bar:
                break
            place(buf, brass(n(name), dur * beat * 0.95, 1.0), t, 0.3, 0.05)
            place(buf, string_note(n(name) + 12, dur * beat * 0.95, 4200.0, 0.8), t, 0.1, -0.1)
            t += dur * beat
    # низ: литавры-басы на сильные доли
    for b in range(8, bars):
        prog = prog_a if (b // 8) % 2 == 0 else prog_b
        chord = prog[(b // 2) % 4]
        place(buf, string_note(n(chord[1][0]), bar * 0.95, 900.0, 1.0), b * bar, 0.35, 0.0)
    buf = reverb(buf, 2.4, 0.3)
    # петля: последние 2 с плавно уходят, первые — плавно входят
    fade = int(0.04 * SR)
    buf[:fade] *= np.linspace(0, 1, fade)[:, None]
    end = int(bars * bar * SR)
    buf = buf[:end]
    buf[-fade:] *= np.linspace(1, 0, fade)[:, None]
    write("revenge", master(buf, 0.92))


# ============================ «СЕНТЯБРЬ» ============================

def epilogue():
    bpm = 80.0
    beat = 60.0 / bpm
    bar = beat * 4
    prog = [("G", ["G2", "D3", "G3", "B3"]), ("D", ["F#2", "D3", "F#3", "A3"]), ("Em", ["E2", "B2", "E3", "G3"]), ("C", ["C2", "G2", "C3", "E3"]),
            ("G", ["B1", "D3", "G3", "B3"]), ("Am", ["A1", "E2", "A2", "C3"]), ("D", ["D2", "A2", "D3", "F#3"]), ("G", ["G2", "D3", "G3", "B3"])]
    bars = 32
    total = bars * bar + 3.0
    buf = np.zeros((int(total * SR), 2))
    for b in range(bars):
        t0 = b * bar
        chord = prog[b % 8]
        notes = [n(x) for x in chord[1]]
        # фортепиано: бас на раз, арпеджио восьмыми
        place(buf, piano(notes[0], bar * 0.9, 0.9), t0, 0.5, -0.2)
        arp = [notes[1], notes[2], notes[3], notes[2] + 12 if b % 2 else notes[3] + 5, notes[3], notes[2], notes[1] + 12, notes[2]]
        for s in range(8):
            place(buf, piano(arp[s] + 12, beat * 0.5, 0.45 + (0.12 if s % 4 == 0 else 0.0)), t0 + s * beat / 2, 0.35, 0.25 - (s % 2) * 0.3)
        # тёплые струнные с 9-го такта
        if b >= 8:
            place(buf, pad([m + 12 for m in notes[1:]], bar * 0.98, 1.0, 1300.0), t0, 0.12, 0.0)
    # мелодия колокольчиков (с 9-го такта) — простая, песенная
    mel = [("B5", 1), ("A5", 1), ("G5", 2), ("A5", 1), ("B5", 1), ("D6", 2), ("C6", 1), ("B5", 1), ("A5", 2), ("G5", 1), ("A5", 1), ("B5", 2),
           ("B5", 1), ("C6", 1), ("D6", 2), ("E6", 1), ("D6", 1), ("B5", 2), ("C6", 1), ("B5", 1), ("A5", 2), ("G5", 4)]
    for rep in range(2):
        t = (8 + rep * 12) * bar
        for name, dur in mel:
            place(buf, bell(n(name) - 12, 0.9), t, 0.16, 0.15)
            place(buf, piano(n(name) - 12, dur * beat * 0.9, 0.5), t, 0.18, -0.05)
            t += dur * beat
    buf = reverb(buf, 2.8, 0.34, 4200.0)
    fade = int(0.04 * SR)
    buf[:fade] *= np.linspace(0, 1, fade)[:, None]
    end = int(bars * bar * SR)
    buf = buf[:end]
    buf[-fade:] *= np.linspace(1, 0, fade)[:, None]
    write("epilogue", master(buf, 0.8))


if __name__ == "__main__":
    which = sys.argv[1:] or ["revenge", "epilogue"]
    if "revenge" in which:
        revenge()
    if "epilogue" in which:
        epilogue()
