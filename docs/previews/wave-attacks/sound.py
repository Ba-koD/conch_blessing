"""Writes 파동 (Wave)'s firing sound, resources/sfx/conch_wave_1..4.wav.

A sound that plays with every shot has to stay pleasant for a whole fight
(the rules 진's bolts follow): quiet, a soft onset with no click, almost nothing
above 1.5 kHz, no fast pulsing, and every take a little different. Each take
is a low "whum" whose pitch slides down (the wave leaving) under a soft
breath of band-limited noise. Run it from the repository root:

    python docs/previews/wave-attacks/sound.py

Each take is matched to the vanilla tear-firing samples (read in place from
extracted_resources) by the loudest 50 ms after A-weighting, how loud the ear
finds it: plain RMS made the low body read as loud as the vanilla pop while it
sounded much quieter (user report 2026-12-12). The game plays it at the
engine's own tear volume, 1.0.
"""
from pathlib import Path
import base64
import io
import json
import math
import sys
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'resources' / 'sfx'
VANILLA = ROOT.parents[1] / 'extracted_resources' / 'resources' / 'sfx'
RATE = 44100
LENGTH = 0.34


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def envelope(t, attack, decay):
    rise = np.where(t < attack, 0.5 - 0.5 * np.cos(np.pi * np.clip(t / attack, 0, 1)), 1.0)
    return rise * np.exp(-np.maximum(t - attack, 0) / decay)


def take(seed, base, slide, breath):
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * LENGTH)) / RATE
    # the body: a sine sliding from base down by `slide` over 0.2 s
    freq = base * (1 - slide * (1 - np.exp(-t / 0.07)))
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    body = (np.sin(phase) + 0.18 * np.sin(2 * phase)) * envelope(t, 0.014, 0.075)
    # the breath: noise between about 250 Hz and 1.4 kHz
    noise = lowpass(highpass(rng.standard_normal(t.size), 300), 2000)
    noise /= np.max(np.abs(noise))
    air = breath * noise * envelope(t, 0.022, 0.06)
    x = lowpass(body + air, 2200)
    # no click at either end
    fade = int(RATE * 0.03)
    x[-fade:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, fade))
    x -= np.linspace(x[0], x[-1], x.size) * 0  # starts at 0 already
    return x


def a_weighted(x):
    spectrum = np.fft.rfft(x)
    f = np.fft.rfftfreq(x.size, 1 / RATE)
    f2 = f * f
    ra = (12194.0 ** 2 * f2 * f2) / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2))
                                      * (f2 + 12194.0 ** 2))
    return np.fft.irfft(spectrum * ra * 10 ** (2.0 / 20), x.size)


def bandpass(x, centres, q):
    """A band-pass biquad whose centre follows `centres` sample by sample."""
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(x.size):
        w0 = 2 * math.pi * centres[i] / RATE
        alpha = math.sin(w0) / (2 * q)
        a0, a1, a2 = 1 + alpha, -2 * math.cos(w0), 1 - alpha
        v = (alpha * x[i] - alpha * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1, y2, y1 = x1, x[i], y1, v
        y[i] = v
    return y


def glide(t, start, drop, tau):
    return start * (1 - drop * (1 - np.exp(-t / tau)))


def finish(x, low, high):
    x = lowpass(highpass(x, low), high)
    fade = int(RATE * 0.04)
    x[-fade:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, fade))
    return x


def ripple(seed, k):
    """A: a mid tone sliding down with a slight tremble, a soft breath above it."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.38)) / RATE
    f = glide(t, 500 * k, 0.34, 0.09) * (1 + 0.012 * np.sin(2 * np.pi * 6.5 * t))
    ph = 2 * np.pi * np.cumsum(f) / RATE
    tone = (np.sin(ph) + 0.32 * np.sin(2 * ph + 0.3) + 0.1 * np.sin(3 * ph)) * envelope(t, 0.02, 0.11)
    air = bandpass(rng.standard_normal(t.size), glide(t, 1800 * k, 0.5, 0.1), 1.2)
    air = 0.45 * air / np.max(np.abs(air)) * envelope(t, 0.03, 0.09)
    return finish(tone + air, 220, 3800)


def sonar(seed, k):
    """B: a clear, softened ping with two short echoes."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.42)) / RATE
    f = glide(t, 880 * k, 0.12, 0.1)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    ping = (np.sin(ph) + 0.22 * np.sin(2 * ph)) * envelope(t, 0.01, 0.12)
    air = lowpass(highpass(rng.standard_normal(t.size), 900), 3000)
    ping = ping + 0.12 * air / np.max(np.abs(air)) * envelope(t, 0.01, 0.05)
    out = ping.copy()
    for delay, gain in ((0.038, 0.32), (0.075, 0.16)):
        n = int(RATE * delay)
        out[n:] += gain * ping[:-n]
    return finish(out, 300, 4000)


def breeze(seed, k):
    """C: a breath of air swept by a resonance, with a faint tone under it."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.4)) / RATE
    air = bandpass(rng.standard_normal(t.size), glide(t, 1400 * k, 0.6, 0.12), 3.0)
    air = air / np.max(np.abs(air)) * envelope(t, 0.03, 0.13)
    ph = 2 * np.pi * np.cumsum(glide(t, 420 * k, 0.28, 0.1)) / RATE
    tone = 0.3 * np.sin(ph) * envelope(t, 0.02, 0.1)
    return finish(air + tone, 250, 4000)


def thump(seed, k):
    """The first sound: a low whum (the user found it dull, 2026-12-13)."""
    base, slide, breath = 300 * k, 0.40, 0.50
    return take(seed, base, slide, breath)


# The user's second round (2026-12-13): A-C still read as shots ("쏘는 소리").
# A shot is a sharp onset, a pitch falling away and a short end; a spreading
# wave swells in over 60-90 ms, holds or rises in pitch, opens up brighter and
# fades long.
def swell(t, attack, decay):
    rise = np.clip(t / attack, 0, 1)
    rise = rise * rise * (3 - 2 * rise)
    return rise * np.exp(-np.maximum(t - attack, 0) / decay)


def soften(x, high=1300, low=200):
    """No sharp edge (user, 2026-12-13: "날카로운 소리 없애라"): four one-pole
    low-passes (24 dB an octave) above `high`, nothing under `low`, and a long
    fade at the end."""
    x = highpass(x, low)
    for _ in range(4):
        x = lowpass(x, high)
    fade = int(RATE * 0.06)
    x[-fade:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, fade))
    return x


def bloom(seed, k):
    """D: a soft chord (root and fifth) swelling in and opening brighter."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.55)) / RATE
    env = swell(t, 0.07, 0.17)
    pad = np.zeros_like(t)
    for freq, gain in ((330 * k, 1.0), (330 * k * 1.004, 0.7), (495 * k, 0.55), (660 * k, 0.25)):
        pad += gain * np.sin(2 * np.pi * freq * t + rng.uniform(0, 6.28))
    air = lowpass(highpass(rng.standard_normal(t.size), 800), 3000)
    x = (pad / 2.5 + 0.06 * air / np.max(np.abs(air))) * env
    # the brightness opens up as it swells: a low-pass sweeping from 700 Hz to 3 kHz
    out = np.zeros_like(x)
    acc = 0.0
    for i in range(x.size):
        cutoff = 700 + 2300 * min(1.0, t[i] / 0.12)
        a = math.exp(-2 * math.pi * cutoff / RATE)
        acc = (1 - a) * x[i] + a * acc
        out[i] = acc
    return soften(out)


def swellripple(seed, k):
    """E: air opening up and rippling twice as it spreads."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.55)) / RATE
    centres = 420 * k + 480 * k * np.clip(t / 0.2, 0, 1)
    air = bandpass(rng.standard_normal(t.size), centres, 1.6)
    air /= np.max(np.abs(air))
    ripple_ = 1 - 0.28 * np.sin(2 * np.pi * 9 * t) ** 2 * np.exp(-t / 0.12)
    tone = 0.4 * np.sin(2 * np.pi * np.cumsum(glide(t, 360 * k, -0.08, 0.15)) / RATE)
    return soften((0.6 * air * ripple_ + tone) * swell(t, 0.08, 0.16))


def airwave(seed, k):
    """F: a push of air spreading out ("hwooh"), a faint tone rising under it."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.6)) / RATE
    air = bandpass(rng.standard_normal(t.size), 450 * k + 300 * k * np.clip(t / 0.25, 0, 1), 1.2)
    air /= np.max(np.abs(air))
    tone = 0.45 * np.sin(2 * np.pi * np.cumsum(glide(t, 300 * k, -0.25, 0.18)) / RATE)
    return soften((0.7 * air + tone) * swell(t, 0.09, 0.2))


def lowwave(seed, k):
    """G (user, 2026-12-13: "낮은파동소리 쏘는소리 없게"): a low "woooom" that
    swells in and fades long, no strike, no ping, no hiss. The first sound was
    low too, but struck and stopped ("퉁"); this one only swells."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.6)) / RATE
    f = glide(t, 128 * k, -0.08, 0.2)
    x = np.zeros_like(t)
    # The pitch is heard from the harmonics (260-640 Hz) with little of the
    # 128 Hz fundamental itself: matched to the ear's loudness, a strong
    # fundamental made small speakers break up (user report "깨지는데").
    # Only the second and third harmonics stay (a stack up to the fifth read
    # as an edge, user 2026-12-13), and everything over 600 Hz goes.
    for detune, gain in ((1.0, 1.0), (1.005, 0.6)):
        ph = 2 * np.pi * np.cumsum(f * detune) / RATE + rng.uniform(0, 6.28)
        x += gain * (0.3 * np.sin(ph) + np.sin(2 * ph) + 0.35 * np.sin(3 * ph))
    x = highpass(highpass(x, 150), 150)
    return soften(x * swell(t, 0.08, 0.2), high=600, low=70)


# The user liked G and asked for more in its direction (2026-12-13): low,
# swelling, nothing shot-like, nothing above 600 Hz.
def voice(t, f, rng, parts=((0.3, 1), (1.0, 2), (0.35, 3))):
    ph = 2 * np.pi * np.cumsum(f) / RATE + rng.uniform(0, 6.28)
    return sum(g * np.sin(n * ph) for g, n in parts)


def low_finish(x):
    return soften(highpass(highpass(x, 140), 140), high=600, low=60)


def deepripple(seed, k):
    """H: a deeper tone (about 100 Hz) undulating slowly like water."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.62)) / RATE
    f = 100 * k * (1 + 0.018 * np.sin(2 * np.pi * 5 * t + 1.0))
    x = voice(t, f, rng, ((0.25, 1), (1.0, 2), (0.5, 3), (0.15, 4)))
    return low_finish(x * swell(t, 0.09, 0.21))


def doubleswell(seed, k):
    """I: a wave and a smaller one following it."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.66)) / RATE
    f = glide(t, 138 * k, -0.06, 0.2)
    x = voice(t, f, rng)
    env = swell(t, 0.07, 0.13) + 0.45 * swell(np.maximum(t - 0.17, 0), 0.07, 0.15) * (t > 0.17)
    return low_finish(x * env)


def settling(seed, k):
    """J: the pitch settles slowly downward and fades long (slow, not a "pew")."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.7)) / RATE
    f = glide(t, 150 * k, 0.2, 0.35)
    x = voice(t, f, rng)
    return low_finish(x * swell(t, 0.08, 0.26))


def widewave(seed, k):
    """K: three slightly detuned voices for a wide, soft spread."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.62)) / RATE
    f = glide(t, 125 * k, -0.07, 0.2)
    x = sum(gain * voice(t, f * d, rng) for d, gain in ((1.0, 1.0), (1.008, 0.7), (0.992, 0.7)))
    return low_finish(x * swell(t, 0.09, 0.2))


def sub(seed, k):
    """L: a real sub-bass tone near 60 Hz with a little of its next harmonics."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.7)) / RATE
    f = glide(t, 60 * k, -0.06, 0.25)
    x = voice(t, f, rng, ((1.0, 1), (0.45, 2), (0.2, 3)))
    return soften(x * swell(t, 0.1, 0.24), high=320, low=30)


def subsafe(seed, k):
    """M: heard at about 60 Hz from its harmonics (120-300 Hz) with little of
    the 60 Hz itself, so small speakers do not break up."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.7)) / RATE
    f = glide(t, 60 * k, -0.06, 0.25)
    x = voice(t, f, rng, ((0.15, 1), (1.0, 2), (0.8, 3), (0.5, 4), (0.25, 5)))
    return soften(highpass(highpass(x * swell(t, 0.1, 0.24), 100), 100), high=400, low=60)


# Sub-bass weighed on the ear (user, 2026-12-13: "극저음이 살짝 부담스럽긴하네
# 약간 더 듣기 좋게"): 80-95 Hz, heard from rounded harmonics, no pressure.
def heavy(seed, k):
    """N: about 85 Hz, heavier than G without the sub's pressure."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.65)) / RATE
    f = glide(t, 85 * k, -0.06, 0.22)
    x = voice(t, f, rng, ((0.2, 1), (1.0, 2), (0.45, 3), (0.12, 4)))
    return soften(highpass(highpass(x * swell(t, 0.1, 0.22), 120), 120), high=500, low=60)


def round_(seed, k):
    """O: about 95 Hz, round and soft, the faintest undulation."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.65)) / RATE
    f = glide(t, 95 * k, -0.05, 0.22)
    x = voice(t, f, rng, ((0.35, 1), (1.0, 2), (0.25, 3)))
    x *= 1 - 0.08 * np.sin(2 * np.pi * 4 * t) ** 2
    return soften(highpass(highpass(x * swell(t, 0.1, 0.22), 120), 120), high=450, low=60)


def warm(seed, k):
    """P: about 80 Hz, two voices slightly apart for warmth."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.65)) / RATE
    f = glide(t, 80 * k, -0.06, 0.22)
    x = sum(g * voice(t, f * d, rng, ((0.25, 1), (1.0, 2), (0.4, 3))) for d, g in ((1.0, 1.0), (1.006, 0.7)))
    return soften(highpass(highpass(x * swell(t, 0.1, 0.22), 110), 110), high=450, low=60)


VARIANTS = {'heavy': heavy, 'round': round_, 'warm': warm, 'sub': sub, 'subsafe': subsafe, 'deepripple': deepripple, 'doubleswell': doubleswell, 'settling': settling, 'widewave': widewave,
            'lowwave': lowwave, 'bloom': bloom, 'swellripple': swellripple, 'airwave': airwave,
            'ripple': ripple, 'sonar': sonar, 'breeze': breeze, 'thump': thump}
TAKES = [(11, 1.0), (23, 0.94), (37, 1.06), (41, 0.98)]


def loudest(x, window=0.05):
    n = int(RATE * window)
    power = np.convolve(x * x, np.ones(n) / n, mode='valid')
    return 10 * np.log10(np.max(power) + 1e-12)


def read(path):
    with wave.open(str(path)) as w:
        frames = w.readframes(w.getnframes())
        width, channels = w.getsampwidth(), w.getnchannels()
    dtype = {1: np.int8, 2: np.int16, 4: np.int32}[width]
    data = np.frombuffer(frames, dtype=dtype).astype(float) / float(np.iinfo(dtype).max)
    return data.reshape(-1, channels).mean(axis=1)


def write(path, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype('<i2')
    with wave.open(str(path), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def vanilla_target():
    levels = []
    for name in ('tear fire 4.wav', 'tear fire 5.wav'):
        path = VANILLA / name
        if path.exists():
            levels.append(loudest(a_weighted(read(path))))
    return float(np.mean(levels)) if levels else -24.3


HEADROOM = 0.45  # peak cap: two overlapping waves stay under full scale


def matched(x, target):
    x = x * 10 ** ((target - loudest(a_weighted(x))) / 20)
    peak = np.max(np.abs(x))
    return x * (HEADROOM / peak) if peak > HEADROOM else x


def wav_bytes(x):
    buffer = io.BytesIO()
    pcm = (np.clip(x, -1, 1) * 32767).astype('<i2')
    with wave.open(buffer, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    return buffer.getvalue()


def preview():
    """docs/previews/wave-attacks/sound-preview.html: every variant beside the vanilla tear sound."""
    target = vanilla_target()
    sounds = {}
    g = [matched(lowwave(seed, k), target) for seed, k in TAKES]
    level = float(np.mean([loudest(a_weighted(x), 0.3) for x in g]))
    sounds['lowwave'] = [base64.b64encode(wav_bytes(x)).decode() for x in g]
    for name in ('heavy', 'round', 'warm', 'subsafe', 'sub', 'deepripple', 'doubleswell', 'settling', 'widewave'):
        takes = []
        for seed, k in TAKES:
            x = VARIANTS[name](seed, k)
            x = x * 10 ** ((level - loudest(a_weighted(x), 0.3)) / 20)
            peak = np.max(np.abs(x))
            takes.append(x * (HEADROOM / peak) if peak > HEADROOM else x)
        short = level - np.mean([loudest(a_weighted(x), 0.3) for x in takes])
        print(f'{name}: {short:.1f} dB short of G (peak cap)' if short > 0.1 else f'{name}: as loud as G')
        sounds[name] = [base64.b64encode(wav_bytes(x)).decode() for x in takes]
    sounds['vanilla'] = [base64.b64encode((VANILLA / n).read_bytes()).decode()
                         for n in ('tear fire 4.wav', 'tear fire 5.wav') if (VANILLA / n).exists()]
    labels = [('lowwave', 'G 낮은 파동 (지금 게임 소리)', '낮은 "우웅"이 서서히 부풀었다 사라짐'),
              ('heavy', 'N 묵직한 파동', '약 85Hz. G보다 낮고 묵직하지만 극저음의 압박감은 없음'),
              ('round', 'O 둥근 저음', '약 95Hz. 둥글고 부드럽게, 아주 살짝 일렁임'),
              ('warm', 'P 따뜻한 저음', '약 80Hz. 두 목소리가 살짝 어긋나 따뜻하게 퍼짐'),
              ('sub', 'L 극저음', '실제 60Hz. 헤드폰·좋은 스피커에서 묵직, 작은 스피커에서는 깨지거나 묻힐 수 있음'),
              ('subsafe', 'M 극저음 (스피커 안전형)', '60Hz 높이로 들리지만 배음(120~300Hz)으로 만들어 깨지지 않음'),
              ('deepripple', 'H 깊은 물결', '더 낮은 음(약 100Hz)이 물결처럼 천천히 일렁임'),
              ('doubleswell', 'I 두 겹 울림', '큰 파동 뒤로 작은 파동이 한 번 더 따라옴'),
              ('settling', 'J 가라앉는 파동', '음이 아주 천천히 내려앉으며 길게 사라짐'),
              ('widewave', 'K 넓은 파동', '살짝 어긋난 세 목소리가 겹쳐 넓고 부드럽게 퍼짐'),
              ('vanilla', '원래 발사음', '비교용 (게임에서는 파동 소리를 0.75로 내서 이것과 크기를 맞춤)')]
    rows = ''.join(f'<div class="row"><div><b>{title}</b><br><small>{note}</small></div>'
                   f'<button onclick="once(\'{key}\')">한 번</button>'
                   f'<button onclick="burst(\'{key}\')">연사처럼 6번</button></div>' for key, title, note in labels)
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>파동 소리 후보</title>
<style>body{{font-family:sans-serif;max-width:640px;margin:24px auto;padding:0 12px;background:#15171c;color:#e8e8e8}}
.row{{display:flex;gap:10px;align-items:center;padding:12px;border-bottom:1px solid #333}}.row div{{flex:1}}
button{{padding:8px 12px;border-radius:6px;border:1px solid #556;background:#2a2f3a;color:#fff;cursor:pointer}}
small{{color:#aab}}</style></head><body><h2>파동 소리 후보</h2>
<p><small>모두 600Hz 위가 없고 쏘는 느낌 없이 서서히 부풉니다. 후보는 지금 게임 소리(G)와 같은 크기로 맞췄습니다. 게임처럼 매번 녹음본 4개 중 하나를 고르고 음높이를 ±6% 바꿉니다.
"연사처럼 6번"은 0.37초 간격(기본 연사)으로 이어 틉니다.</small></p>{rows}
<script>const S={json.dumps(sounds)};const ctx=new (window.AudioContext||window.webkitAudioContext)();const B={{}};
async function buf(k,i){{const id=k+i;if(!B[id]){{const b=Uint8Array.from(atob(S[k][i]),c=>c.charCodeAt(0)).buffer;B[id]=await ctx.decodeAudioData(b);}}return B[id];}}
async function once(k,at){{await ctx.resume();const i=Math.floor(Math.random()*S[k].length);const s=ctx.createBufferSource();
s.buffer=await buf(k,i);s.playbackRate.value=k==='vanilla'?1:1+(Math.random()*2-1)*0.06;const g=ctx.createGain();g.gain.value=k==='vanilla'?1:0.75;s.connect(g);g.connect(ctx.destination);s.start(at||0);}}
async function burst(k){{await ctx.resume();const t=ctx.currentTime+0.05;for(let n=0;n<6;n++)await once(k,t+n*0.37);}}
</script></body></html>'''
    def above(x, hz):
        spectrum = np.abs(np.fft.rfft(x)) ** 2
        f = np.fft.rfftfreq(x.size, 1 / RATE)
        return 100 * spectrum[f >= hz].sum() / spectrum.sum()
    for name in ('heavy', 'round', 'warm'):
        x = VARIANTS[name](11, 1.0)
        print(f'{name}: energy above 2 kHz {above(x, 2000):.2f}%, above 4 kHz {above(x, 4000):.3f}%')
    for n in ('tear fire 4.wav', 'tear fire 5.wav'):
        if (VANILLA / n).exists():
            x = read(VANILLA / n)
            print(f'vanilla {n}: energy above 2 kHz {above(x, 2000):.2f}%, above 4 kHz {above(x, 4000):.3f}%')
    out = Path(__file__).with_name('sound-preview.html')
    out.write_text(html, encoding='utf-8')
    print(out)


def main():
    vanilla = []
    for name in ('tear fire 4.wav', 'tear fire 5.wav'):
        path = VANILLA / name
        if path.exists():
            data = read(path)
            vanilla.append(loudest(a_weighted(data)))
            print(f'vanilla {name}: loudest 50 ms {loudest(data):.1f} dB, A-weighted {vanilla[-1]:.1f} dB')
    target = float(np.mean(vanilla)) if vanilla else -24.3
    make = VARIANTS[CHOSEN]
    for i, (seed, k) in enumerate(TAKES, 1):
        x = matched(make(seed, k), target)
        low = lowpass(lowpass(x, 180), 180)
        print(f'  take {i}: share of energy under 180 Hz {100 * np.sum(low * low) / np.sum(x * x):.0f}%')
        path = OUT / f'conch_wave_{i}.wav'
        write(path, x)
        print(f'{path.name}: loudest 50 ms {loudest(x):.1f} dB, A-weighted {loudest(a_weighted(x)):.1f} dB, '
              f'peak {20 * np.log10(np.max(np.abs(x))):.1f} dB')


# Round 4 (user, 2026-12-13: "지금 연사 5인데도 꽤나 소리가 거슬리는데"). Wave
# doubles the tears, so Isaac fires about 5.45 waves a second, not the 2.7 the
# earlier preview played them at. At that rate N's 0.65 s sound overlaps three
# or four times, its takes 6% apart in pitch beat against each other (85 Hz
# against 90 Hz is a 5 Hz throb, the rate the ear finds most grating), and the
# whole stream pulses at the fire rate. A sound that repeats this fast needs:
# no pitch differences between overlapping copies (or no pitch at all), a short
# body so few copies overlap, little pulsing, and a level that falls as the
# rate rises so the stream stays as loud as a slow one (`rate_gain`).
REF_RATE = 2.7      # shots a second at which a wave plays at full volume
MIN_GAIN = 0.35     # the quietest it gets, however fast the shots come
FAST = 5.45         # Isaac's waves a second with Wave (tears x2)


def rate_gain(rate):
    """Each wave's volume at `rate` sounds a second: the stream's energy stays
    what it is at REF_RATE."""
    return max(MIN_GAIN, min(1.0, math.sqrt(REF_RATE / max(rate, 1e-6))))


def heavy_short(seed, k):
    """Q: N's voice (about 85 Hz) made for repeating: every take the same pitch,
    so overlapping copies cannot beat, and half as long."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.4)) / RATE
    f = 85 * (1 + 0.04 * np.clip(t / 0.2, 0, 1))
    third = 0.3 + 2.5 * (k - 1)          # the takes differ in colour only
    x = voice(t, f, rng, ((0.2, 1), (1.0, 2), (max(0.1, third), 3), (0.08, 4)))
    return soften(highpass(highpass(x * swell(t, 0.05, 0.085), 120), 120), high=450, low=60)


def breath(seed, k):
    """R: a soft push of air ("후웅") with no pitch at all; copies blend like
    wind instead of beating, and its colour sinks a little as it leaves."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.42)) / RATE
    centres = (520 - 200 * np.clip(t / 0.25, 0, 1)) * k
    air = bandpass(rng.standard_normal(t.size), centres, 0.9)
    air /= np.max(np.abs(air))
    return soften(air * swell(t, 0.045, 0.1), high=850, low=120)


def underwater(seed, k):
    """S: a muffled "웅" as if under water: a little air over a soft low voice
    whose pitch is the same in every take."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.42)) / RATE
    air = bandpass(rng.standard_normal(t.size), (260 + 160 * np.clip(t / 0.12, 0, 1)) * k, 1.3)
    air /= np.max(np.abs(air))
    tone = voice(t, 95 * (1 + 0.03 * np.clip(t / 0.2, 0, 1)), rng, ((0.3, 1), (1.0, 2), (0.2, 3)))
    tone /= np.max(np.abs(tone))
    return soften((0.75 * air + 0.55 * tone) * swell(t, 0.05, 0.09), high=520, low=70)


def drop(seed, k):
    """T: a round, soft low note; the game plays successive waves on a minor
    pentatonic scale, wandering a step at a time, so overlapping notes are
    consonant and never the same note twice in a row."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.38)) / RATE
    x = voice(t, np.full(t.size, 110.0), rng, ((0.45, 1), (1.0, 2), (0.3 * k, 3)))
    return soften(highpass(x * swell(t, 0.03, 0.09), 90), high=700, low=60)


def wind(seed, k):
    """U: R's air, slower to rise and longer to fade, so that at a fast fire
    rate the copies run together into one soft rush instead of pulsing."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * 0.7)) / RATE
    centres = (460 - 160 * np.clip(t / 0.4, 0, 1)) * k
    air = bandpass(rng.standard_normal(t.size), centres, 0.8)
    air /= np.max(np.abs(air))
    return soften(air * swell(t, 0.09, 0.17), high=750, low=110)


PENTATONIC = [0, 3, 5, 7, 10, 12]
ROUND4 = {
    # key: (maker, pitch spread, scale walk)
    'heavy_short': (heavy_short, 0.0, False),
    'breath': (breath, 0.0, False),
    'wind': (wind, 0.0, False),
    'underwater': (underwater, 0.0, False),
    'drop': (drop, 0.0, True),
}


def resample(x, ratio):
    if abs(ratio - 1) < 1e-9:
        return x
    n = int(x.size / ratio)
    return np.interp(np.arange(n) * ratio, np.arange(x.size), x)


def stream(takes, rate, seconds, gain_rule, spread, walk, volume=1.0, seed=5):
    """`seconds` of waves at `rate` a second, as the game would play them."""
    rng = np.random.default_rng(seed)
    gap = max(1 / rate, 2 / 30)
    out = np.zeros(int(RATE * (seconds + 1)))
    step = 2
    n = 0
    while n * gap < seconds:
        x = takes[rng.integers(len(takes))]
        if walk:
            step = max(0, min(len(PENTATONIC) - 1, step + (1 if rng.random() < 0.5 else -1)))
            ratio = 2 ** (PENTATONIC[step] / 12)
        else:
            ratio = 1 + spread * (rng.random() * 2 - 1)
        x = resample(x, ratio) * volume * (rate_gain(rate) if gain_rule else 1)
        at = int(RATE * n * gap)
        out[at:at + x.size] += x[:out.size - at]
        n += 1
    return out[:int(RATE * seconds)]


def stream_metrics(x, reference):
    """How a stream of waves sits on the ear, against the vanilla tear stream:
    its loudness (A-weighted mean power), how much it throbs (envelope
    modulation at 1-20 Hz, where the ear finds pulsing most grating), how rough
    it is (20-150 Hz) and how bright (spectral centroid)."""
    a, ra = a_weighted(x), a_weighted(reference)
    level = 10 * np.log10(np.mean(a * a) + 1e-12) - 10 * np.log10(np.mean(ra * ra) + 1e-12)
    analytic = np.abs(np.fft.ifft(np.fft.fft(x) * np.concatenate(
        ([1], 2 * np.ones((x.size - 1) // 2), [1] if x.size % 2 == 0 else [], np.zeros((x.size - 1) // 2)))))
    env = lowpass(lowpass(analytic, 300), 300)[::22]          # about 2 kHz
    env = env[int(env.size * 0.15):]                          # skip the start
    rate = RATE / 22
    spectrum = np.abs(np.fft.rfft(env - env.mean())) ** 2
    f = np.fft.rfftfreq(env.size, 1 / rate)
    norm = env.size ** 2 * env.mean() ** 2 / 2
    throb = 100 * math.sqrt(spectrum[(f >= 1) & (f < 20)].sum() / norm)
    rough = 100 * math.sqrt(spectrum[(f >= 20) & (f < 150)].sum() / norm)
    power = np.abs(np.fft.rfft(x)) ** 2
    centroid = float((np.fft.rfftfreq(x.size, 1 / RATE) * power).sum() / power.sum())
    return level, throb, rough, centroid


def preview_repeat():
    """docs/previews/wave-attacks/sound-repeat-preview.html: round 4, heard at
    the real fire rate, beside the current sound and the vanilla tears."""
    vanilla = [read(VANILLA / n) for n in ('tear fire 4.wav', 'tear fire 5.wav') if (VANILLA / n).exists()]
    reference = stream(vanilla, FAST, 4, False, 0.0, False)
    current = [read(OUT / f'conch_wave_{i}.wav') for i in range(1, 5)]
    sounds = {'vanilla': vanilla, 'current': current, 'current_rule': current}
    rows = {'vanilla': (0.0, False, 1.0, False), 'current': (0.06, False, 0.75, False),
            'current_rule': (0.0, False, 0.75, True)}
    # each candidate's stream at FAST sits 4 dB under the vanilla tear stream
    for key, (make, spread, walk) in ROUND4.items():
        takes = [make(seed, k) for seed, k in TAKES]
        x = stream(takes, FAST, 4, True, spread, walk)
        level = stream_metrics(x, reference)[0]
        scale = 10 ** ((-4.0 - level) / 20)
        takes = [t * scale for t in takes]
        peak = max(np.max(np.abs(t)) for t in takes)
        if peak > HEADROOM:
            takes = [t * HEADROOM / peak for t in takes]
            print(f'{key}: capped at the peak, {20 * math.log10(HEADROOM / peak):.1f} dB')
        sounds[key] = takes
        rows[key] = (spread, walk, 1.0, True)
    metrics = {}
    for key, (spread, walk, volume, rule) in rows.items():
        x = stream(sounds[key], FAST, 4, rule, spread, walk, volume)
        metrics[key] = stream_metrics(x, reference)
        print(f'{key:13s} level {metrics[key][0]:+5.1f} dB  throb {metrics[key][1]:5.1f}%  '
              f'rough {metrics[key][2]:5.1f}%  centroid {metrics[key][3]:5.0f} Hz')
    encoded = {k: [base64.b64encode(wav_bytes(t)).decode() for t in v] for k, v in sounds.items()}
    labels = [
        ('current', '지금 게임 소리 (N 묵직한 파동)', '0.65초, 녹음본마다 음높이 ±6%. 빠른 연사에서 겹치며 웅웅 맥놀이가 생김'),
        ('current_rule', 'N + 새 규칙만', '같은 소리에 음높이 차이 없애기와 연사 따라 작아지기만 적용'),
        ('heavy_short', 'Q 짧은 묵직한 파동', 'N의 목소리 그대로, 길이 절반, 모든 녹음본 같은 음높이라 겹쳐도 맥놀이 없음'),
        ('breath', 'R 숨결', '음높이 없는 공기 밀림 "후웅". 겹치면 바람처럼 섞일 뿐 웅웅대지 않음'),
        ('wind', 'U 바람결', 'R보다 천천히 부풀고 길게 사라져서, 빠른 연사에서는 끊기지 않는 부드러운 바람 소리 하나로 이어짐'),
        ('underwater', 'S 물속 울림', '물속에서 듣는 듯 먹먹한 "웅". 공기와 낮은 목소리를 섞음'),
        ('drop', 'T 음계 물결', '둥근 낮은 음. 파동마다 5음계를 한 칸씩 오르내려 겹쳐도 화음이 되고 같은 음이 반복되지 않음'),
        ('vanilla', '원래 눈물 발사음', '비교용: 파동 없이 같은 연사로 쏠 때'),
    ]
    rule = {k: v for k, v in rows.items()}
    table = ''.join(
        f'<tr><td>{title.split(" (")[0]}</td><td>{metrics[key][0]:+.1f} dB</td><td>{metrics[key][1]:.0f}%</td>'
        f'<td>{metrics[key][2]:.0f}%</td><td>{metrics[key][3]:.0f} Hz</td></tr>' for key, title, _ in labels)
    rows_html = ''.join(
        f'<div class="row"><div><b>{title}</b><br><small>{note}</small></div>'
        f'<button onclick="once(\'{key}\')">한 번</button>'
        f'<button onclick="burst(\'{key}\')">3초 연사</button></div>' for key, title, note in labels)
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>파동 소리: 연사용 후보</title>
<style>body{{font-family:sans-serif;max-width:700px;margin:24px auto;padding:0 12px;background:#15171c;color:#e8e8e8}}
.row{{display:flex;gap:10px;align-items:center;padding:12px;border-bottom:1px solid #333}}.row div{{flex:1}}
button{{padding:8px 12px;border-radius:6px;border:1px solid #556;background:#2a2f3a;color:#fff;cursor:pointer}}
small{{color:#aab}}table{{border-collapse:collapse;margin:12px 0;font-size:13px}}td,th{{padding:4px 10px;border-bottom:1px solid #333;text-align:right}}
td:first-child,th:first-child{{text-align:left}}input[type=range]{{width:260px}}</style></head><body>
<h2>파동 소리: 빠른 연사용 후보</h2>
<p><small>파동은 연사를 2배로 올려서 아이작 기본이 초당 약 5.45번입니다(지난 미리듣기는 그 절반 속도로 들려서 문제가 덜 들렸습니다).
"3초 연사"는 아래 속도로 게임처럼 매번 녹음본 하나를 고르고 규칙대로 음높이와 크기를 정해 틉니다.
새 후보는 연사가 빨라질수록 한 번의 소리가 작아져서(초당 2.7번 이하에서 100%, 5.45번에서 70%, 최소 35%) 전체 크기가 느린 연사 때와 비슷하게 유지됩니다.</small></p>
<p>연사: <input id="rate" type="range" min="2" max="15" step="0.05" value="5.45" oninput="show()"> <b id="rv"></b></p>
{rows_html}
<h3>측정 (초당 5.45번, 4초)</h3>
<table><tr><th></th><th>크기 (원래 눈물 대비)</th><th>출렁임 1~20Hz</th><th>거칠기 20~150Hz</th><th>밝기</th></tr>{table}</table>
<p><small>출렁임은 소리 크기가 1~20Hz로 오르내리는 정도(4Hz 근처가 가장 거슬림), 거칠기는 20~150Hz 떨림, 밝기는 소리의 무게중심 주파수입니다. 숫자는 참고용이고 귀로 고르면 됩니다.</small></p>
<script>const S={json.dumps(encoded)};const R={json.dumps(rule)};const P={json.dumps(PENTATONIC)};
const ctx=new (window.AudioContext||window.webkitAudioContext)();const B={{}};let step=2;
function rate(){{return parseFloat(document.getElementById('rate').value);}}
function gain(r){{return Math.max({MIN_GAIN},Math.min(1,Math.sqrt({REF_RATE}/r)));}}
function show(){{const r=rate();document.getElementById('rv').textContent=r.toFixed(2)+'번/초 (표시 연사 '+r.toFixed(2)+', 새 규칙 소리 크기 '+Math.round(gain(r)*100)+'%)';}}show();
async function buf(k,i){{const id=k+i;if(!B[id]){{const b=Uint8Array.from(atob(S[k][i]),c=>c.charCodeAt(0)).buffer;B[id]=await ctx.decodeAudioData(b);}}return B[id];}}
async function once(k,at,r){{await ctx.resume();const [spread,walk,vol,rule]=R[k];const i=Math.floor(Math.random()*S[k].length);
const s=ctx.createBufferSource();s.buffer=await buf(k,i);
if(walk){{step=Math.max(0,Math.min(P.length-1,step+(Math.random()<0.5?1:-1)));s.playbackRate.value=Math.pow(2,P[step]/12);}}
else s.playbackRate.value=1+(Math.random()*2-1)*spread;
const g=ctx.createGain();g.gain.value=vol*(rule?gain(r||{REF_RATE}):1);s.connect(g);g.connect(ctx.destination);s.start(at||0);}}
async function burst(k){{await ctx.resume();const r=rate();const gap=Math.max(1/r,2/30);const t=ctx.currentTime+0.08;
for(let n=0;n*gap<3;n++)await once(k,t+n*gap,r);}}
</script></body></html>'''
    out = Path(__file__).with_name('sound-repeat-preview.html')
    out.write_text(html, encoding='utf-8')
    print(out)


# The variant the game uses (written to resources/sfx by `main`).
CHOSEN = 'heavy'

if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == 'preview':
        preview()
    elif len(sys.argv) > 1 and sys.argv[1] == 'repeat':
        preview_repeat()
    else:
        main()
