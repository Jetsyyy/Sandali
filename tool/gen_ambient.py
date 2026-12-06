"""Generates Sandali's ambient focus loops (pure synthesis, no third-party audio).

Each loop is 30 s and seamless (the tail is cross-faded into the head), then
encoded to AAC (.m4a) with ffmpeg, which plays on Android, Chrome, Firefox
and Safari.

    python3 tool/gen_ambient.py .
"""
import os, subprocess, sys, tempfile, wave
import numpy as np

SR = 22050
LOOP = 30.0
XF = 2.0  # cross-fade seconds
rng = np.random.default_rng(7)
N = int(SR * (LOOP + XF))


def fft_filter(x, f_lo=0, f_hi=SR / 2, tilt=0.0):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = ((f >= f_lo) & (f <= f_hi)).astype(float)
    if tilt: g *= np.where(f > 0, (np.maximum(f, 20) / 1000.0) ** tilt, 0)
    return np.fft.irfft(X * g, len(x))


def norm(x, peak=0.6):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def brown():
    w = rng.standard_normal(N)
    b = np.cumsum(w); b -= np.convolve(b, np.ones(4001) / 4001, 'same')  # remove drift
    return norm(fft_filter(b, 25, 4000), 0.55)


def rain():
    base = fft_filter(rng.standard_normal(N), 400, 9000, tilt=-0.6) * 0.5
    drops = np.zeros(N)
    for _ in range(int(LOOP * 90)):
        i = rng.integers(0, N - 800); f = rng.uniform(1800, 5000); n = rng.integers(150, 700)
        t = np.arange(n) / SR
        drops[i:i + n] += rng.uniform(0.05, 0.35) * np.sin(2 * np.pi * f * t) * np.exp(-t * rng.uniform(60, 160))
    rumble = fft_filter(rng.standard_normal(N), 30, 250) * 0.6
    return norm(base + drops + rumble, 0.55)


def ocean():
    n = fft_filter(rng.standard_normal(N), 60, 3500, tilt=-0.8)
    t = np.arange(N) / SR
    # Waves every ~7.5 s (4 per 30 s loop, so it stays periodic).
    swell = 0.25 + 0.75 * (0.5 - 0.5 * np.cos(2 * np.pi * t / 7.5)) ** 2.2
    hiss = fft_filter(rng.standard_normal(N), 2500, 9000) * swell ** 3 * 0.35
    return norm(n * swell + hiss, 0.55)


def fan():
    t = np.arange(N) / SR
    air = fft_filter(rng.standard_normal(N), 80, 2500, tilt=-0.4)
    hum = 0.12 * np.sin(2 * np.pi * 100 * t) + 0.05 * np.sin(2 * np.pi * 200 * t)  # 100 Hz: whole cycles in 30 s
    wobble = 1 + 0.05 * np.sin(2 * np.pi * t / 3.0)
    return norm(air * wobble + hum, 0.5)


def night():
    t = np.arange(N) / SR
    bed = fft_filter(rng.standard_normal(N), 80, 1200) * 0.25
    c = np.zeros(N)
    for start in np.arange(0.3, LOOP, 1.15):  # cricket chirps
        for k in range(3):
            i = int((start + k * 0.07 + rng.uniform(0, 0.03)) * SR); n = int(0.045 * SR)
            if i + n >= N: continue
            tt = np.arange(n) / SR
            c[i:i + n] += np.sin(2 * np.pi * 4300 * tt) * np.sin(np.pi * tt / 0.045) ** 2 * 0.25
    for at in (6.0, 19.0):  # distant owl, of course
        n = int(0.6 * SR); tt = np.arange(n) / SR; i = int(at * SR)
        c[i:i + n] += 0.18 * np.sin(2 * np.pi * 390 * tt * (1 + 0.05 * np.sin(np.pi * tt / 0.6))) * np.sin(np.pi * tt / 0.6) ** 1.5
    return norm(bed + c, 0.5)


def seamless(x):
    L = int(LOOP * SR); X = int(XF * SR)
    out = x[:L].copy()
    fade = np.linspace(0, 1, X)
    out[:X] = x[L:L + X] * (1 - fade) + x[:X] * fade
    return out


def write_m4a(path, s):
    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as f:
        tmp = f.name
    with wave.open(tmp, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(s, -1, 1) * 32767).astype('<i2').tobytes())
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'aac', '-b:a', '48k', path], check=True)
    os.unlink(tmp)


if __name__ == '__main__':
    root = sys.argv[1] if len(sys.argv) > 1 else '.'
    out = os.path.join(root, 'assets/ambient'); os.makedirs(out, exist_ok=True)
    for name, f in [('rain', rain), ('ocean', ocean), ('brown', brown), ('fan', fan), ('night', night)]:
        write_m4a(os.path.join(out, name + '.m4a'), seamless(f()))
        print('wrote', name)
