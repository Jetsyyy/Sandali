"""Generates Sandali's built-in sounds (pure synthesis, no third-party audio)."""
import numpy as np, wave, sys, os
SR = 22050
def env(n, a=0.01, d=1.0):
    t = np.arange(n) / SR
    e = np.minimum(1, t / a) * np.exp(-t / d)
    return e
def tone(f, dur, d=0.6, harm=(1,), amps=(1,)):
    n = int(SR * dur); t = np.arange(n) / SR
    s = sum(a * np.sin(2*np.pi*f*h*t) for h, a in zip(harm, amps))
    return s * env(n, 0.005, d)
def place(buf, s, at):
    i = int(at * SR); buf[i:i+len(s)] += s[:len(buf)-i]
def chime(): # gentle rising arpeggio
    b = np.zeros(int(SR*3.0))
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5]):
        place(b, tone(f, 2.0, 0.7, (1, 2, 3), (1, .3, .1)), i*0.28)
    return b
def hoot(): # owl "hoo-hoo"
    b = np.zeros(int(SR*3.0))
    for at, f0, dur in [(0.1, 420, 0.35), (0.6, 400, 0.7)]:
        n = int(SR*dur); t = np.arange(n)/SR
        f = f0 * (1 + 0.08*np.sin(np.pi*t/dur)) 
        ph = 2*np.pi*np.cumsum(f)/SR
        s = (np.sin(ph) + 0.25*np.sin(2*ph)) * np.sin(np.pi*t/dur)**1.5
        s += 0.02*np.random.default_rng(1).standard_normal(n)*np.sin(np.pi*t/dur)
        place(b, s, at)
    return b
def bell(): # classic double ring
    b = np.zeros(int(SR*2.5))
    for k in range(10):
        place(b, tone(880, 0.12, 0.08, (1, 2.76, 5.4), (1, .5, .25)) + tone(1320, 0.12, 0.08), k*0.12)
    return b
def beep(): # digital alarm beep-beep-beep-beep
    b = np.zeros(int(SR*2.0)); n = int(SR*0.09)
    sq = np.sign(np.sin(2*np.pi*2000*np.arange(n)/SR)) * 0.5
    for g in range(2):
        for k in range(4): place(b, sq, g*1.0 + k*0.16)
    return b
def silence(): return np.zeros(int(SR*0.3))
def write(path, s):
    if np.max(np.abs(s)) > 0: s = s / np.max(np.abs(s)) * 0.85
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((s * 32767).astype('<i2').tobytes())
root = sys.argv[1]
for name, fn in [('chime', chime), ('hoot', hoot), ('bell', bell), ('beep', beep), ('silence', silence)]:
    s = fn()
    write(os.path.join(root, 'assets/sounds', name + '.wav'), s)
    if name != 'silence':
        write(os.path.join(root, 'android/app/src/main/res/raw', 'sandali_' + name + '.wav'), s)
print('ok')
