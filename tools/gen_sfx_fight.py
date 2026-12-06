"""Синтез звуков для QTE-драки: свист удара мимо (whoosh), падение тела (fall), блок (block).
Запуск: tools\\.venv\\Scripts\\python.exe tools\\gen_sfx_fight.py  -> audio/sfx/*.wav (44.1 кГц, моно)."""
import os
import numpy as np
import soundfile as sf

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio", "sfx")
rng = np.random.default_rng(7)


def lowpass(x, a):
    """Однополюсный фильтр: a в (0..1), меньше — глуше. a может меняться во времени (массив)."""
    y = np.zeros_like(x)
    acc = 0.0
    a = np.broadcast_to(a, x.shape)
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def env(n, att, rel):
    t = np.arange(n) / SR
    e = np.minimum(1.0, t / att) * np.exp(-np.maximum(0.0, t - att) / rel)
    return e


def save(name, x, peak=0.8):
    x = x / (np.abs(x).max() + 1e-9) * peak
    fade = int(0.01 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    sf.write(os.path.join(OUT, name + ".wav"), x.astype(np.float32), SR, subtype="PCM_16")
    print("  ", name, "%.2f c" % (len(x) / SR))


def whoosh(seed, dur=0.32):
    n = int(dur * SR)
    t = np.linspace(0, 1, n)
    noise = np.random.default_rng(seed).standard_normal(n)
    sweep = 0.04 + 0.5 * np.sin(np.pi * t) ** 2          # фильтр открывается в середине
    x = lowpass(noise, sweep) - lowpass(noise, sweep * 0.15)
    return x * np.sin(np.pi * t) ** 1.5


def fall():
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    thump = np.sin(2 * np.pi * (70 - 30 * t) * t) * env(n, 0.004, 0.09)
    body = lowpass(rng.standard_normal(n), 0.06) * env(n, 0.006, 0.12) * 3.0
    # второй удар — плечо и голова чуть позже
    d = int(0.13 * SR)
    second = np.zeros(n)
    second[d:] = (np.sin(2 * np.pi * 95 * t[: n - d]) * env(n - d, 0.003, 0.06) * 0.6
                  + lowpass(rng.standard_normal(n - d), 0.1) * env(n - d, 0.003, 0.05) * 1.5)
    rattle = lowpass(rng.standard_normal(n), 0.35) * env(n, 0.05, 0.08) * 0.25
    return thump + body + second + rattle


def block():
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * 140 * t) * env(n, 0.002, 0.04)
    slap = lowpass(rng.standard_normal(n), 0.3) * env(n, 0.001, 0.025) * 1.4
    return tone + slap


if __name__ == "__main__":
    for i, s in enumerate((11, 23, 37)):
        save("whoosh%d" % (i + 1), whoosh(s, 0.28 + 0.04 * i), 0.7)
    save("fall", fall(), 0.9)
    save("block", block(), 0.8)
