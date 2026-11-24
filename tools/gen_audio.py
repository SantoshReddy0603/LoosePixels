#!/usr/bin/env python3
"""Synthesises every sound effect and music track into audio/*.wav.

Pure square, triangle and noise channels, like an old sound chip.
Run from the project root:  python3 tools/gen_audio.py
"""
import os
import wave

import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio")


# ---------------------------------------------------------------- primitives

def t_axis(dur):
    return np.arange(int(dur * RATE)) / RATE


def phase_of(freq, dur):
    """Integrates a (possibly varying) frequency into a phase in cycles."""
    n = int(dur * RATE)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,)) if np.ndim(freq) == 0 else np.asarray(freq, dtype=float)
    return np.cumsum(f) / RATE


def square(freq, dur, duty=0.5):
    ph = phase_of(freq, dur) % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def triangle(freq, dur):
    ph = phase_of(freq, dur) % 1.0
    tri = 4.0 * np.abs(ph - 0.5) - 1.0
    # 4-bit stepping, like the classic triangle channel
    return np.round(tri * 7.5) / 7.5


def noise(dur, rate_hz=RATE, seed=0):
    rng = np.random.default_rng(seed)
    n = int(dur * RATE)
    step = max(1, int(RATE / rate_hz))
    vals = rng.choice([-1.0, 1.0], size=n // step + 2)
    return np.repeat(vals, step)[:n]


def sweep(f0, f1, dur, curve=1.0):
    x = np.linspace(0.0, 1.0, int(dur * RATE), endpoint=False) ** curve
    return f0 + (f1 - f0) * x


def env(dur, a=0.005, d=0.0, s=1.0, r=0.05):
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    e = np.ones(n) * s
    if a > 0:
        e = np.where(t < a, t / a, e)
    if d > 0:
        m = (t >= a) & (t < a + d)
        e = np.where(m, 1.0 - (1.0 - s) * (t - a) / d, e)
    if r > 0:
        rel = t > dur - r
        e = np.where(rel, e * np.clip((dur - t) / r, 0, 1), e)
    return e


def decay(dur, k=8.0):
    return np.exp(-k * t_axis(dur))


def steps(signal, levels=16):
    """Quantises the volume envelope to chip-style steps."""
    return np.round(signal * levels) / levels


def lowpass(x, a=0.2):
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += a * (v - acc)
        y[i] = acc
    return y


def cat(*parts):
    return np.concatenate(parts)


def pad(x, dur):
    n = int(dur * RATE)
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def echo(x, delay=0.12, fb=0.35, taps=3):
    d = int(delay * RATE)
    out = np.concatenate([x, np.zeros(d * taps)])
    for k in range(1, taps + 1):
        out[d * k:d * k + len(x)] += x * (fb ** k)
    return out


def write(name, x, peak=0.85):
    os.makedirs(OUT, exist_ok=True)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


def blip(freq, dur, duty=0.25, k=10.0):
    return square(freq, dur, duty) * steps(decay(dur, k))


# ---------------------------------------------------------------- effects

def make_sfx():
    s = {}
    d = 0.13
    s["jump"] = square(sweep(260, 720, d, 0.6), d, 0.25) * steps(env(d, 0.002, r=0.06))
    d = 0.07
    s["land"] = lowpass(noise(d, 4000, 1), 0.25) * decay(d, 40) * 0.9
    d = 0.06
    s["absorb"] = square(sweep(900, 1350, d), d, 0.5) * steps(decay(d, 30)) * 0.6
    s["pickup"] = cat(blip(midi(84), 0.05, 0.5, 20), blip(midi(91), 0.09, 0.5, 18)) * 0.7
    d = 0.16
    s["stretch"] = square(sweep(180, 520, d, 0.7), d, 0.125) * steps(env(d, 0.004, r=0.08)) * 0.6
    d = 0.14
    s["drop"] = mix(square(sweep(520, 140, d, 0.5), d, 0.5) * steps(decay(d, 14)) * 0.6,
                    lowpass(noise(d, 3000, 2), 0.2) * decay(d, 30))
    d = 0.36
    trem = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 24 * t_axis(d)))
    s["recall"] = square(sweep(220, 1100, d, 1.4), d, 0.25) * trem * env(d, 0.01, r=0.1) * 0.55
    d = 0.18
    s["thud"] = mix(triangle(sweep(110, 45, d), d) * decay(d, 14),
                    lowpass(noise(d, 2500, 3), 0.15) * decay(d, 26) * 0.8)
    d = 0.16
    s["push"] = lowpass(noise(d, 1800, 4), 0.12) * env(d, 0.02, r=0.08) * 0.9
    d = 0.2
    vib = 1 + 0.05 * np.sin(2 * np.pi * 30 * t_axis(d))
    s["bounce"] = square(sweep(180, 640, d, 0.5) * vib, d, 0.5) * steps(decay(d, 9)) * 0.6
    d = 0.14
    s["stomp"] = mix(square(sweep(420, 90, d, 0.6), d, 0.5) * steps(decay(d, 12)) * 0.6,
                     noise(0.05, 6000, 5) * decay(0.05, 40) * 0.7)
    d = 0.28
    buzz = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 60 * t_axis(d)))
    s["burn"] = mix(noise(d, 11000, 6) * buzz * decay(d, 6) * 0.6,
                    square(sweep(1400, 700, d), d, 0.125) * decay(d, 10) * 0.35)
    d = 0.34
    crunch = cat(noise(0.04, 9000, 7), noise(0.06, 3000, 8) * 0.8, noise(0.24, 1200, 9) * 0.6)
    s["crack"] = crunch[: int(d * RATE)] * pad(decay(d, 7), d)
    notes = [76, 72, 67, 60, 55]
    s["die"] = cat(*[blip(midi(n), 0.09, 0.5, 12) for n in notes]) * 0.7
    notes = [60, 64, 67, 72, 76, 79]
    s["respawn"] = echo(cat(*[blip(midi(n), 0.05, 0.25, 18) for n in notes]), 0.08, 0.3, 2) * 0.6
    d = 0.32
    stair = np.repeat(np.array([120, 140, 160, 180, 200, 230, 260, 290]), int(d * RATE / 8) + 1)[: int(d * RATE)]
    s["door_open"] = square(stair, d, 0.5) * env(d, 0.005, r=0.1) * 0.45
    d = 0.18
    s["flow"] = cat(blip(midi(79), 0.04, 0.5, 30), blip(midi(83), 0.04, 0.5, 30), blip(midi(88), 0.1, 0.5, 20)) * 0.4
    notes = [72, 76, 79, 84, 88]
    s["gem"] = echo(cat(*[blip(midi(n), 0.07, 0.5, 10) for n in notes], blip(midi(91), 0.3, 0.5, 6)), 0.11, 0.4, 3) * 0.6
    # clear: a short fanfare
    lead = cat(blip(midi(72), 0.1, 0.5, 6), blip(midi(76), 0.1, 0.5, 6), blip(midi(79), 0.1, 0.5, 6),
               square(midi(84), 0.5, 0.5) * steps(env(0.5, 0.005, 0.2, 0.5, 0.25)))
    harm = cat(np.zeros(int(0.3 * RATE)), square(midi(76), 0.5, 0.25) * steps(env(0.5, 0.005, 0.2, 0.4, 0.25)) * 0.5)
    bass = cat(triangle(midi(48), 0.3) * 0.8, triangle(midi(48), 0.5) * env(0.5, r=0.25) * 0.8)
    s["clear"] = echo(mix(lead, harm, bass), 0.14, 0.25, 2)
    d = 1.1
    gl = sweep(300, 2400, d, 1.6)
    arp = np.repeat(np.array([1.0, 1.25, 1.5, 2.0]), int(RATE * 0.03) + 1)
    arp = np.tile(arp, int(d * RATE / len(arp)) + 2)[: int(d * RATE)]
    s["restore"] = echo(square(gl * arp, d, 0.25) * env(d, 0.02, r=0.5) * 0.5, 0.09, 0.4, 3)
    s["deny"] = cat(square(150, 0.07, 0.5) * 0.5, np.zeros(int(0.03 * RATE)), square(110, 0.1, 0.5) * decay(0.1, 10) * 0.5)
    for k, v in s.items():
        write(k, v, 0.8)
    return list(s.keys())


# ---------------------------------------------------------------- music

SCALES = {
    "major": [0, 2, 4, 5, 7, 9, 11],
    "minor": [0, 2, 3, 5, 7, 8, 10],
    "dorian": [0, 2, 3, 5, 7, 9, 10],
    "mixo": [0, 2, 4, 5, 7, 9, 10],
    "harm": [0, 2, 3, 5, 7, 8, 11],
}


def degree_note(root, scale, deg):
    """deg is 0-based scale degree, may be negative or beyond 7."""
    sc = SCALES[scale]
    octave, idx = divmod(deg, 7)
    return root + 12 * octave + sc[idx]


def chord_notes(root, scale, deg):
    return [degree_note(root, scale, deg + k) for k in (0, 2, 4)]


class Song:
    def __init__(self, bpm, root, scale, form, seed):
        """form is a list of (section name, chord degrees per bar)."""
        self.bpm = bpm
        self.root = root
        self.scale = scale
        self.prog = []              # chord degree per bar (0-based)
        self.sections = {}
        for name, prog in form:
            start = len(self.prog)
            self.prog += list(prog)
            self.sections.setdefault(name, []).extend(range(start, len(self.prog)))
        self.step = 60.0 / bpm / 4  # one 16th
        self.bars = len(self.prog)
        self.n = int(self.bars * 16 * self.step * RATE)
        self.rng = np.random.default_rng(seed)
        self.tracks = []

    def part(self, *names):
        """Bar indices covered by the named sections."""
        out = set()
        for name in names:
            out |= set(self.sections.get(name, ()))
        return out

    def at(self, step_i):
        return int(round(step_i * self.step * RATE))

    def place(self, buf, sig, step_i):
        a = self.at(step_i) % self.n
        end = a + len(sig)
        if end <= self.n:
            buf[a:end] += sig
        else:
            k = self.n - a
            buf[a:] += sig[:k]
            buf[: end - self.n] += sig[k:]   # wrap so the loop is seamless

    def note(self, kind, n, length_steps, vol=1.0, duty=0.5, vib=0.0, k=None):
        d = length_steps * self.step
        f = midi(n)
        if vib > 0:
            t = t_axis(d)
            f = f * (1 + vib * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.15, 0, 1))
        if kind == "sq":
            w = square(f, d, duty)
        else:
            w = triangle(f, d)
        e = env(d, 0.004, 0.08, 0.65, min(0.05, d * 0.4)) if k is None else steps(decay(d, k))
        return w * e * vol

    # ---- channels
    def bass(self, pattern="8ths", vol=0.5, octave=-24, bars=None):
        buf = np.zeros(self.n)
        for b, deg in enumerate(self.prog):
            if bars is not None and b not in bars:
                continue
            r = degree_note(self.root, self.scale, deg) + octave
            if pattern == "8ths":
                for s in range(0, 16, 2):
                    n = r + (12 if s in (6, 14) else 0)
                    self.place(buf, self.note("tri", n, 2, vol), b * 16 + s)
            elif pattern == "drive":
                for s in range(0, 16, 2):
                    self.place(buf, self.note("tri", r + (12 if s % 4 == 2 else 0), 2, vol), b * 16 + s)
            elif pattern == "long":
                self.place(buf, self.note("tri", r, 8, vol), b * 16)
                self.place(buf, self.note("tri", r + 7, 8, vol * 0.9), b * 16 + 8)
            elif pattern == "walk":
                ch = chord_notes(self.root, self.scale, deg)
                seq = [ch[0], ch[1], ch[2], ch[1]]
                for i, n in enumerate(seq):
                    self.place(buf, self.note("tri", n + octave, 4, vol), b * 16 + i * 4)
        self.tracks.append(buf)

    def arp(self, rate=2, vol=0.18, duty=0.125, octave=0, shape=(0, 1, 2, 1), k=14.0, bars=None):
        buf = np.zeros(self.n)
        for b, deg in enumerate(self.prog):
            if bars is not None and b not in bars:
                continue
            ch = chord_notes(self.root, self.scale, deg)
            ch = ch + [ch[0] + 12]
            for i, s in enumerate(range(0, 16, rate)):
                n = ch[shape[i % len(shape)]] + octave
                self.place(buf, self.note("sq", n, rate, vol, duty, k=k), b * 16 + s)
        self.tracks.append(buf)

    def pad(self, vol=0.1, duty=0.25, bars=None):
        buf = np.zeros(self.n)
        for b, deg in enumerate(self.prog):
            if bars is not None and b not in bars:
                continue
            for n in chord_notes(self.root, self.scale, deg)[1:]:
                self.place(buf, self.note("sq", n, 16, vol, duty), b * 16)
        self.tracks.append(buf)

    def melody(self, vol=0.26, duty=0.25, octave=12, density=0.6, delay=True, rhythm=None, bars=None):
        """A motif from chord tones, repeated in an A A' B A shape."""
        buf = np.zeros(self.n)
        rng = self.rng
        motif_len = 2  # bars
        rhythm = rhythm or [0, 3, 6, 8, 10, 12, 14]

        def make_motif():
            m = []
            for bar in range(motif_len):
                for s in rhythm:
                    if rng.random() < density or s == 0:
                        m.append((bar * 16 + s, int(rng.choice([0, 1, 2, 2, 3, 4, -1]))))
            return m

        a = make_motif()
        bmotif = make_motif()
        for phrase in range(self.bars // motif_len):
            if bars is not None and phrase * motif_len not in bars:
                continue
            pick = bmotif if phrase % 4 == 2 else a
            vary = phrase % 4 == 1
            notes = list(pick)
            for i, (s, off) in enumerate(notes):
                bar = phrase * motif_len + s // 16
                deg = self.prog[bar % self.bars]
                o = off + (1 if vary and i == len(notes) - 1 else 0)
                n = degree_note(self.root, self.scale, deg + o) + octave
                nxt = notes[i + 1][0] if i + 1 < len(notes) else motif_len * 16
                length = max(1, min(6, nxt - s))
                self.place(buf, self.note("sq", n, length, vol, duty, vib=0.012), phrase * motif_len * 16 + s)
        if delay:
            d = int(self.step * 3 * RATE)
            buf = buf + np.roll(buf, d) * 0.3
        self.tracks.append(buf)

    def drums(self, kick=(0, 8), snare=(4, 12), hat=2, vol=0.5, fill=True, bars=None):
        buf = np.zeros(self.n)
        kd = 0.12
        ksig = triangle(sweep(140, 40, kd, 0.5), kd) * decay(kd, 18) * vol
        sd = 0.12
        ssig = noise(sd, 7000, 11) * decay(sd, 22) * vol * 0.55
        hd = 0.03
        hsig = noise(hd, 11025, 12) * decay(hd, 90) * vol * 0.22
        for b in range(self.bars):
            if bars is not None and b not in bars:
                continue
            last = fill and (b % 8 == 7 or (b + 1 < self.bars and b + 1 not in bars and bars is not None))
            for s in kick:
                self.place(buf, ksig, b * 16 + s)
            for s in snare:
                self.place(buf, ssig, b * 16 + s)
            if last:
                for s in (13, 14, 15):
                    self.place(buf, ssig * 0.8, b * 16 + s)
            if hat:
                for s in range(0, 16, hat):
                    self.place(buf, hsig * (1.0 if s % 4 == 2 else 0.6), b * 16 + s)
        self.tracks.append(buf)

    def render(self):
        return np.sum(self.tracks, axis=0)


def make_music():
    songs = {}

    A = [0, 5, 2, 6]
    s = Song(96, 57, "dorian", [("in", A), ("a", A * 2), ("b", [3, 4, 3, 1] * 2), ("a2", A * 2)], 1)   # title
    s.bass("long", 0.45, bars=s.part("a", "b", "a2"))
    s.arp(2, 0.14, 0.125, 12, (0, 1, 2, 3, 2, 1))
    s.pad(0.06, bars=s.part("in", "b"))
    s.melody(0.2, 0.25, 12, 0.5, bars=s.part("a", "a2"))
    s.melody(0.17, 0.5, 12, 0.4, bars=s.part("b"))
    songs["title"] = s

    s = Song(72, 57, "minor", [("a", [0, 3, 5, 4] * 2), ("b", [5, 3, 0, 4] * 2)], 2)   # story: quiet
    s.bass("long", 0.35)
    s.arp(2, 0.12, 0.25, 12, (0, 2, 1, 3), bars=s.part("a"))
    s.arp(4, 0.12, 0.25, 12, (0, 1, 2, 3), bars=s.part("b"))
    s.pad(0.05, bars=s.part("b"))
    songs["story"] = s

    A = [0, 4, 5, 3]
    s = Song(120, 60, "major", [("in", A), ("a", A * 2), ("a2", A * 2), ("b", [5, 3, 0, 4] * 2), ("a3", A * 2)], 3)
    s.bass("8ths", 0.45, bars=s.part("a", "a2", "a3"))
    s.bass("long", 0.45, bars=s.part("in", "b"))
    s.arp(2, 0.11, 0.125, 12)
    s.melody(0.22, 0.25, 12, 0.65, bars=s.part("a", "a2", "a3"))
    s.melody(0.2, 0.5, 12, 0.45, bars=s.part("b"))
    s.drums((0, 8, 10), (4, 12), 2, 0.45, bars=s.part("a", "a2", "a3"))
    s.drums((0,), (), 4, 0.3, fill=False, bars=s.part("b"))
    songs["world0"] = s

    A = [0, 6, 3, 0]
    s = Song(126, 62, "mixo", [("in", A), ("a", A * 2), ("b", [3, 4, 5, 6] * 2), ("a2", A * 2), ("c", [5, 3, 6, 0] * 2)], 4)
    s.bass("walk", 0.45)
    s.arp(1, 0.08, 0.125, 12, (0, 1, 2, 3), bars=s.part("in", "a", "a2", "c"))
    s.pad(0.05, bars=s.part("b"))
    s.melody(0.22, 0.5, 12, 0.55, rhythm=[0, 2, 4, 6, 10, 12], bars=s.part("a", "a2"))
    s.melody(0.2, 0.25, 12, 0.5, rhythm=[0, 4, 6, 8, 12], bars=s.part("b"))
    s.melody(0.2, 0.125, 24, 0.4, rhythm=[0, 3, 6, 8, 11, 14], bars=s.part("c"))
    s.drums((0, 6, 8), (4, 12), 4, 0.45, bars=s.part("a", "b", "a2", "c"))
    songs["world1"] = s

    A = [0, 0, 5, 6]
    s = Song(112, 52, "minor", [("in", A), ("a", A * 2), ("a2", A * 2), ("b", [3, 4, 3, 6] * 2), ("a3", A * 2)], 5)
    s.bass("drive", 0.5)
    s.arp(4, 0.13, 0.5, 12, (0, 2, 1, 2), bars=s.part("a", "a2", "a3"))
    s.arp(2, 0.1, 0.125, 12, (0, 1, 2, 3), bars=s.part("b"))
    s.melody(0.22, 0.25, 12, 0.6, rhythm=[0, 3, 6, 8, 11, 14], bars=s.part("a", "a2", "a3"))
    s.melody(0.2, 0.5, 12, 0.5, rhythm=[0, 4, 8, 10, 12], bars=s.part("b"))
    s.drums((0, 3, 8, 11), (4, 12), 2, 0.55, bars=s.part("in", "a", "a2", "a3"))
    s.drums((0, 8), (12,), 4, 0.45, bars=s.part("b"))
    songs["world2"] = s

    A = [0, 5, 2, 4]
    s = Song(132, 54, "harm", [("in", A), ("a", A * 2), ("b", [5, 6, 4, 4] * 2), ("a2", A * 2), ("c", [3, 0, 5, 4] * 2)], 6)
    s.bass("8ths", 0.45, bars=s.part("a", "b", "a2", "c"))
    s.arp(1, 0.09, 0.25, 12, (0, 1, 2, 3, 2, 1))
    s.pad(0.05, bars=s.part("in", "c"))
    s.melody(0.2, 0.125, 12, 0.5, bars=s.part("a", "a2"))
    s.melody(0.2, 0.25, 12, 0.6, rhythm=[0, 2, 3, 6, 8, 11, 14], bars=s.part("b"))
    s.melody(0.18, 0.5, 0, 0.4, bars=s.part("c"))
    s.drums((0, 10), (4, 12), 2, 0.45, bars=s.part("a", "b", "a2"))
    s.drums((0, 8), (), 2, 0.35, bars=s.part("c"))
    songs["world3"] = s

    A = [0, 3, 5, 4]
    s = Song(84, 55, "dorian", [("in", A), ("a", A * 2), ("b", [5, 6, 3, 4] * 2), ("a2", A * 2), ("c", [3, 0, 4, 5] * 2)], 9)   # the deep: slow, swaying
    s.bass("long", 0.42)
    s.arp(2, 0.1, 0.5, 12, (0, 2, 1, 3, 2, 1), bars=s.part("in", "a", "a2", "c"))
    s.pad(0.07, 0.5, bars=s.part("in", "b", "c"))
    s.melody(0.2, 0.5, 12, 0.45, rhythm=[0, 4, 6, 10, 12], bars=s.part("a", "a2"))
    s.melody(0.18, 0.25, 24, 0.35, rhythm=[0, 6, 8, 14], bars=s.part("b"))
    s.drums((0,), (8,), 4, 0.3, fill=False, bars=s.part("a", "b", "a2", "c"))
    songs["world4"] = s

    A = [0, 6, 4, 5]
    s = Song(138, 59, "mixo", [("in", A), ("a", A * 2), ("a2", A * 2), ("b", [3, 3, 4, 4] * 2), ("a3", A * 2)], 10)   # low res: chunky, bouncy
    s.bass("8ths", 0.5, bars=s.part("a", "a2", "b", "a3"))
    s.arp(4, 0.13, 0.125, 12, (0, 3, 1, 2), bars=s.part("in", "a", "a2", "a3"))
    s.arp(2, 0.1, 0.5, 24, (0, 1, 2, 3), bars=s.part("b"))
    s.melody(0.22, 0.125, 12, 0.6, rhythm=[0, 2, 4, 8, 10, 12], bars=s.part("a", "a2", "a3"))
    s.melody(0.2, 0.5, 12, 0.5, rhythm=[0, 4, 8, 12], bars=s.part("b"))
    s.drums((0, 6, 8, 14), (4, 12), 2, 0.5, bars=s.part("a", "a2", "a3"))
    s.drums((0, 8), (12,), 4, 0.4, bars=s.part("in", "b"))
    songs["world5"] = s

    A = [0, 0, 5, 4, 0, 0, 3, 4]
    s = Song(150, 50, "harm", [("in", [0, 0, 0, 4]), ("a", A), ("a2", A), ("b", [5, 5, 3, 4] * 2), ("a3", A), ("c", [0, 6, 5, 4] * 2)], 7)
    s.bass("drive", 0.55)
    s.arp(1, 0.08, 0.125, 12, (0, 1, 2, 1), bars=s.part("a", "a2", "b", "a3", "c"))
    s.melody(0.24, 0.25, 12, 0.7, rhythm=[0, 2, 3, 6, 8, 10, 11, 14], bars=s.part("a", "a2", "a3"))
    s.melody(0.22, 0.5, 12, 0.6, rhythm=[0, 4, 6, 8, 12, 14], bars=s.part("b"))
    s.melody(0.22, 0.125, 24, 0.75, rhythm=[0, 2, 4, 6, 8, 10, 12, 14], bars=s.part("c"))
    s.drums((0, 4, 8, 12), (4, 12), 2, 0.6, bars=s.part("in", "a", "a2", "a3", "c"))
    s.drums((0, 8), (4, 12), 1, 0.55, bars=s.part("b"))
    songs["boss"] = s

    A = [3, 4, 2, 5, 3, 4, 0, 0]
    s = Song(92, 60, "major", [("a", A), ("a2", A), ("b", [5, 3, 4, 0] * 2), ("a3", A)], 8)   # ending: warm
    s.bass("long", 0.45)
    s.arp(2, 0.12, 0.25, 12, (0, 1, 2, 3))
    s.pad(0.07)
    s.melody(0.22, 0.5, 12, 0.55, bars=s.part("a", "a2", "a3"))
    s.melody(0.2, 0.25, 12, 0.45, bars=s.part("b"))
    s.drums((0, 8), (12,), 4, 0.35, fill=False, bars=s.part("a2", "b", "a3"))
    songs["ending"] = s

    for name, song in songs.items():
        write("music_" + name, song.render(), 0.55)
        print("%-7s %5.1f s" % (name, song.n / RATE))
    return list(songs.keys())


if __name__ == "__main__":
    fx = make_sfx()
    mu = make_music()
    print("wrote %d effects and %d tracks to %s" % (len(fx), len(mu), OUT))
