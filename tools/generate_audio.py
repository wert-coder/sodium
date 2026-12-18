#!/usr/bin/env python3
"""Generate the original audio prototypes used by the slice.

Everything here is synthesized from sine waves, notes, and deterministic noise;
no third-party music or samples are involved. Re-run from the repo root:

    python3 tools/generate_audio.py

Outputs 16-bit mono 22.05 kHz WAV files in game/assets/audio/.
"""

from __future__ import annotations

import math
import random
import wave
from array import array
from pathlib import Path

SAMPLE_RATE = 22050
OUTPUT_DIR = Path(__file__).resolve().parents[1] / "game" / "assets" / "audio"


def _write_wav(name: str, samples: list[float], peak: float = 0.8) -> None:
    highest = max((abs(value) for value in samples), default=0.0)
    gain = peak / highest if highest > 0.0 else 1.0
    pcm = array("h", (int(max(-1.0, min(1.0, value * gain)) * 32767) for value in samples))
    path = OUTPUT_DIR / name
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(pcm.tobytes())
    print(f"wrote {path.relative_to(OUTPUT_DIR.parents[1])} ({len(samples) / SAMPLE_RATE:.2f}s)")


def _footstep(seed: int, base_pitch: float) -> list[float]:
    rng = random.Random(seed)
    count = int(SAMPLE_RATE * 0.16)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        attack = min(1.0, time / 0.004)
        envelope = math.exp(-time * 32.0) * attack
        lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.16
        thump = math.sin(2.0 * math.pi * base_pitch * time) * math.exp(-time * 24.0)
        samples.append((lowpass * 1.4 + thump * 0.9) * envelope)
    return samples


def _engine_loop() -> list[float]:
    # 2.0 s at 48 Hz = 96 whole cycles. Every partial and modulation rate is an
    # integer number of cycles, so the loop point is sample-exact.
    duration = 2.0
    count = int(SAMPLE_RATE * duration)
    fundamental = 48.0
    partials = [(1, 1.0), (2, 0.55), (3, 0.34), (4, 0.2), (5, 0.12)]
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        value = 0.0
        for harmonic, amplitude in partials:
            value += math.sin(2.0 * math.pi * fundamental * harmonic * time) * amplitude
        value += math.sin(2.0 * math.pi * 24.0 * time) * 0.3
        value *= 1.0 + 0.12 * math.sin(2.0 * math.pi * 6.0 * time)
        samples.append(math.tanh(value * 1.4))
    return samples


def _engine_stall() -> list[float]:
    """A 1.1 s shut-down: falling 62→22 Hz chug, rattle, then one clunk."""
    duration = 1.1
    count = int(SAMPLE_RATE * duration)
    rng = random.Random(4808)
    samples: list[float] = []
    phase = 0.0
    noise_lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        fall = min(1.0, time / duration)
        frequency = 62.0 - 40.0 * fall ** 0.62
        phase += 2.0 * math.pi * frequency / SAMPLE_RATE
        flutter = 1.0 + 0.22 * math.sin(2.0 * math.pi * 8.4 * time)
        attack = min(1.0, time / 0.02)
        envelope = attack * math.exp(-time * 1.7)
        noise_lowpass += (rng.uniform(-1.0, 1.0) - noise_lowpass) * 0.06
        chug = math.sin(phase) + 0.42 * math.sin(phase * 2.0) + 0.18 * math.sin(phase * 3.0)
        value = (chug * flutter + noise_lowpass * 1.1) * envelope
        if time > 0.76:
            clunk_time = time - 0.76
            value += (
                math.sin(2.0 * math.pi * 84.0 * clunk_time)
                * math.exp(-clunk_time * 19.0)
                * 0.85
            )
        samples.append(value)
    return samples


def _engine_restart() -> list[float]:
    """A 1.35 s starter crank that catches into an uneven idle, then settles."""
    duration = 1.35
    count = int(SAMPLE_RATE * duration)
    rng = random.Random(5711)
    samples: list[float] = []
    catch = 0.62
    idle_phase = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        value = 0.0
        if time < catch:
            # Starter motor: a low pulse train plus a 175 Hz whine.
            starter = min(1.0, time / 0.04) * min(1.0, (catch - time) / 0.05)
            pulse = 0.5 + 0.5 * math.sin(2.0 * math.pi * 11.0 * time - math.pi * 0.5)
            value += (
                math.sin(2.0 * math.pi * 29.0 * time) * pulse * 0.55
                + math.sin(2.0 * math.pi * 175.0 * time) * 0.18
                + rng.uniform(-1.0, 1.0) * 0.07
            ) * starter
        else:
            local = time - catch
            idle_phase += 2.0 * math.pi * 44.0 / SAMPLE_RATE
            rumble = (
                math.sin(idle_phase)
                + 0.46 * math.sin(idle_phase * 2.0)
                + 0.26 * math.sin(idle_phase * 3.0)
                + 0.12 * math.sin(idle_phase * 4.7)
            )
            # The first 0.24 s is uneven, then it smooths out.
            stumble = 1.0 + 0.34 * math.sin(2.0 * math.pi * 6.0 * local) * math.exp(-local * 5.0)
            attack = min(1.0, local / 0.05)
            decay = math.exp(-max(0.0, local - 0.46) * 4.2)
            value += rumble * stumble * attack * decay * 0.8
            value += (
                math.sin(2.0 * math.pi * 58.0 * local)
                * math.exp(-local * 7.0)
                * 0.42
            )
        samples.append(value)
    return samples


def _tone(
    frequency: float,
    duration: float,
    decay: float,
    amplitude: float = 1.0,
    waveform: str = "sine",
) -> list[float]:
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        envelope = min(1.0, time / 0.004) * math.exp(-time * decay)
        phase = 2.0 * math.pi * frequency * time
        if waveform == "square":
            value = 1.0 if math.sin(phase) >= 0.0 else -1.0
        elif waveform == "triangle":
            value = 2.0 / math.pi * math.asin(math.sin(phase))
        else:
            value = math.sin(phase)
        samples.append(value * envelope * amplitude)
    samples.append(0.0)
    return samples


def _mix(target: list[float], source: list[float], offset_seconds: float, gain: float = 1.0) -> None:
    offset = int(offset_seconds * SAMPLE_RATE)
    needed = offset + len(source)
    if len(target) < needed:
        target.extend([0.0] * (needed - len(target)))
    for index, value in enumerate(source):
        target[offset + index] += value * gain


def _ui_click() -> list[float]:
    samples: list[float] = []
    _mix(samples, _tone(1250.0, 0.05, 55.0), 0.0)
    _mix(samples, _tone(620.0, 0.07, 40.0), 0.004, 0.5)
    return samples


def _ui_confirm() -> list[float]:
    samples: list[float] = []
    _mix(samples, _tone(660.0, 0.12, 18.0), 0.0)
    _mix(samples, _tone(990.0, 0.14, 16.0), 0.09)
    return samples


def _cash() -> list[float]:
    samples: list[float] = []
    _mix(samples, _tone(880.0, 0.18, 16.0), 0.0)
    _mix(samples, _tone(1174.66, 0.18, 14.0), 0.07)
    _mix(samples, _tone(1318.51, 0.24, 10.0), 0.14)
    _mix(samples, _tone(1760.0, 0.2, 12.0), 0.22, 0.35)
    return samples


def _door() -> list[float]:
    rng = random.Random(77)
    samples: list[float] = []
    count = int(SAMPLE_RATE * 0.24)
    for index in range(count):
        time = index / SAMPLE_RATE
        thump = math.sin(2.0 * math.pi * 82.0 * time) * math.exp(-time * 22.0)
        click = rng.uniform(-1.0, 1.0) * math.exp(-time * 90.0) * 0.4
        samples.append(thump + click)
    return samples


def _error() -> list[float]:
    samples: list[float] = []
    _mix(samples, _tone(196.0, 0.11, 12.0, waveform="square"), 0.0, 0.4)
    _mix(samples, _tone(147.0, 0.13, 11.0, waveform="square"), 0.12, 0.4)
    return samples


def _impact() -> list[float]:
    rng = random.Random(113)
    count = int(SAMPLE_RATE * 0.28)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.1
        thump = math.sin(2.0 * math.pi * 58.0 * time) * math.exp(-time * 14.0)
        samples.append((thump * 1.3 + lowpass * 1.6) * math.exp(-time * 8.0))
    return samples


def _melee_swing() -> list[float]:
    rng = random.Random(211)
    count = int(SAMPLE_RATE * 0.16)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        attack = min(1.0, time / 0.012)
        envelope = attack * math.exp(-time * 19.0)
        noise = rng.uniform(-1.0, 1.0)
        lowpass += (noise - lowpass) * 0.12
        air = noise - lowpass
        chirp = math.sin(2.0 * math.pi * (180.0 + 720.0 * time) * time)
        samples.append((air * 0.9 + chirp * 0.25) * envelope)
    samples.append(0.0)
    return samples


def _melee_hit() -> list[float]:
    rng = random.Random(307)
    count = int(SAMPLE_RATE * 0.2)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        attack = min(1.0, time / 0.003)
        envelope = attack * math.exp(-time * 24.0)
        lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.18
        thump = math.sin(2.0 * math.pi * 64.0 * time) * math.exp(-time * 17.0)
        samples.append((thump * 1.2 + lowpass * 1.5) * envelope)
    samples.append(0.0)
    return samples


def _melee_block() -> list[float]:
    samples: list[float] = []
    _mix(samples, _tone(520.0, 0.09, 42.0, waveform="triangle"), 0.0, 0.55)
    _mix(samples, _tone(780.0, 0.06, 55.0, waveform="square"), 0.006, 0.22)
    _mix(samples, _tone(190.0, 0.1, 28.0), 0.0, 0.5)
    return samples


def _melee_grab() -> list[float]:
    rng = random.Random(401)
    count = int(SAMPLE_RATE * 0.11)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        envelope = min(1.0, time / 0.008) * math.exp(-time * 30.0)
        lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.09
        thump = math.sin(2.0 * math.pi * 96.0 * time) * math.exp(-time * 24.0)
        samples.append((thump * 0.7 + lowpass * 0.8) * envelope)
    return samples


def _siren_loop() -> list[float]:
    # 2.0 s wail: 650 Hz -> 950 Hz -> 650 Hz, with every partial completing a
    # whole number of cycles so the loop point is sample-exact and click-free.
    duration = 2.0
    count = int(SAMPLE_RATE * duration)
    fundamental = 650.0
    depth = 150.0
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        phase = 2.0 * math.pi * (
            fundamental * time
            + depth * time
            - depth * duration / (2.0 * math.pi)
            * math.sin(2.0 * math.pi * time / duration)
        )
        value = (
            math.sin(phase)
            + 0.32 * math.sin(phase * 2.0)
            + 0.12 * math.sin(phase * 3.0)
            + 0.18 * math.sin(phase * 0.5)
        )
        value *= 0.82 + 0.18 * math.sin(2.0 * math.pi * time / duration)
        samples.append(value)
    return samples


def _bullet_impact() -> list[float]:
    rng = random.Random(509)
    count = int(SAMPLE_RATE * 0.16)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        crack = rng.uniform(-1.0, 1.0) * math.exp(-time * 95.0) * 0.8
        chirp_time = time
        chirp = math.sin(
            2.0 * math.pi * (2200.0 * chirp_time - 4200.0 * chirp_time * chirp_time)
        ) * math.exp(-time * 32.0) * 0.4
        thump = math.sin(2.0 * math.pi * 92.0 * time) * math.exp(-time * 34.0) * 0.45
        samples.append(crack + chirp + thump)
    return samples


def _flesh_hit() -> list[float]:
    rng = random.Random(601)
    count = int(SAMPLE_RATE * 0.2)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        attack = min(1.0, time / 0.003)
        envelope = attack * math.exp(-time * 21.0)
        lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.07
        thump = math.sin(2.0 * math.pi * 68.0 * time) * math.exp(-time * 16.0)
        samples.append((thump * 1.1 + lowpass * 1.5) * envelope)
    return samples


def _hitmarker() -> list[float]:
    samples: list[float] = []
    _mix(samples, _tone(1680.0, 0.055, 95.0, waveform="triangle"), 0.0, 0.7)
    _mix(samples, _tone(2520.0, 0.045, 120.0), 0.004, 0.45)
    return samples


def _tyre_screech() -> list[float]:
    rng = random.Random(733)
    count = int(SAMPLE_RATE * 0.55)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        attack = min(1.0, time / 0.015)
        envelope = attack * math.exp(-time * 4.2)
        noise = rng.uniform(-1.0, 1.0)
        lowpass += (noise - lowpass) * 0.12
        squeal = math.sin(
            2.0 * math.pi * (1360.0 * time - 620.0 * time * time)
        )
        wobble = 1.0 + 0.18 * math.sin(2.0 * math.pi * 27.0 * time)
        samples.append(((noise - lowpass) * 0.55 + squeal * 0.7) * envelope * wobble)
    samples.append(0.0)
    return samples



def _skid_loop() -> list[float]:
    """2 s seamless tyre squeal: whole-cycle partials plus loopable noise."""
    duration = 2.0
    count = int(SAMPLE_RATE * duration)
    noise = _circular_noise(count, 2141, 0.42)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        wobble = 1.0 + 0.16 * math.sin(2.0 * math.pi * 11.0 * time)
        squeal = (
            math.sin(2.0 * math.pi * 1180.0 * time + 0.12 * math.sin(2.0 * math.pi * 9.0 * time))
            + 0.45 * math.sin(2.0 * math.pi * 1760.0 * time)
            + 0.25 * math.sin(2.0 * math.pi * 640.0 * time)
        )
        samples.append((squeal * 0.55 + noise[index] * 0.34) * wobble)
    return samples


def _tyre_roll_loop() -> list[float]:
    """2 s seamless rolling rumble with a wet-road hiss bed."""
    duration = 2.0
    count = int(SAMPLE_RATE * duration)
    hiss = _circular_noise(count, 5521, 0.08)
    body = _circular_noise(count, 5522, 0.018)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        rumble = (
            math.sin(2.0 * math.pi * 54.0 * time) * 0.32
            + math.sin(2.0 * math.pi * 108.0 * time) * 0.12
        )
        swell = 0.78 + 0.22 * math.sin(2.0 * math.pi * 4.0 * time)
        samples.append(
            (body[index] * 0.72 + hiss[index] * 0.46 + rumble) * swell
        )
    return samples


def _car_crash() -> list[float]:
    rng = random.Random(4242)
    count = int(SAMPLE_RATE * 0.55)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        noise = rng.uniform(-1.0, 1.0)
        lowpass += (noise - lowpass) * 0.18
        crunch = (noise - lowpass) * math.exp(-time * 22.0)
        metal = (
            math.sin(2.0 * math.pi * 880.0 * time)
            + 0.6 * math.sin(2.0 * math.pi * 1370.0 * time)
            + 0.35 * math.sin(2.0 * math.pi * 2210.0 * time)
        ) * math.exp(-time * 7.0)
        thump = math.sin(2.0 * math.pi * 52.0 * time) * math.exp(-time * 11.0)
        samples.append(crunch * 1.5 + metal * 0.42 + thump * 1.0)
    return samples


def _circular_noise(count: int, seed: int, smooth: float) -> list[float]:
    """Return loopable noise: the filter wraps, so the last sample feeds the first."""
    rng = random.Random(seed)
    source = [rng.uniform(-1.0, 1.0) for _ in range(count)]
    result = [0.0] * count
    state = 0.0
    for pass_index in range(2):
        for index in range(count):
            state += (source[index] - state) * smooth
            if pass_index == 1:
                result[index] = state
    mean = sum(result) / count
    return [value - mean for value in result]


def _city_day_loop() -> list[float]:
    duration = 8.0
    count = int(SAMPLE_RATE * duration)
    rumble = _circular_noise(count, 9101, 0.012)
    traffic = _circular_noise(count, 9102, 0.28)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        swell = 0.62 + 0.38 * (0.5 + 0.5 * math.sin(2.0 * math.pi * 2.0 * time / duration))
        value = rumble[index] * 3.1 * swell + traffic[index] * 0.18 * swell
        value += math.sin(2.0 * math.pi * 55.0 * time) * 0.035
        value += math.sin(2.0 * math.pi * 82.5 * time) * 0.022
        value += math.sin(2.0 * math.pi * 110.0 * time) * 0.012
        samples.append(value)
    return samples


def _city_night_loop() -> list[float]:
    duration = 8.0
    count = int(SAMPLE_RATE * duration)
    rumble = _circular_noise(count, 9201, 0.009)
    air = _circular_noise(count, 9202, 0.55)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        value = rumble[index] * 1.7 + air[index] * 0.055
        value += math.sin(2.0 * math.pi * 49.0 * time) * 0.018
        # Cricket chirps: ten quiet bursts fit the eight-second loop exactly.
        chirp_time = time % 0.8
        if chirp_time < 0.16:
            envelope = math.sin(math.pi * chirp_time / 0.16) ** 2
            value += math.sin(2.0 * math.pi * 4200.0 * time) * envelope * 0.028
        samples.append(value)
    return samples


def _construction_clank(seed: int, pitch: float) -> list[float]:
    rng = random.Random(seed)
    duration = 0.7
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        attack = min(1.0, time / 0.002)
        envelope = attack * math.exp(-time * 7.0)
        metal = (
            math.sin(2.0 * math.pi * 740.0 * pitch * time) * 0.55
            + math.sin(2.0 * math.pi * 1180.0 * pitch * time) * 0.32
            + math.sin(2.0 * math.pi * 1730.0 * pitch * time) * 0.18
        )
        crack = rng.uniform(-1.0, 1.0) * math.exp(-time * 60.0) * 0.4
        thud = math.sin(2.0 * math.pi * 92.0 * time) * math.exp(-time * 18.0) * 0.35
        samples.append((metal * envelope + crack + thud) * 0.55)
    samples.append(0.0)
    return samples


def _construction_loop() -> list[float]:
    duration = 8.0
    count = int(SAMPLE_RATE * duration)
    rumble = _circular_noise(count, 9301, 0.02)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        value = rumble[index] * 1.2
        value += math.sin(2.0 * math.pi * 42.0 * time) * 0.08
        value += math.sin(2.0 * math.pi * 84.0 * time) * 0.04
        samples.append(value)
    for offset, seed, pitch in [
        (0.08, 9311, 1.0),
        (1.55, 9312, 0.92),
        (3.05, 9313, 1.08),
        (4.35, 9314, 0.97),
        (6.15, 9315, 1.04),
    ]:
        _mix(samples, _construction_clank(seed, pitch), offset, 0.55)
    return samples


def _distant_siren() -> list[float]:
    duration = 3.6
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    phase = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        progress = time / duration
        frequency = 620.0 + 300.0 * math.sin(math.pi * progress)
        phase += 2.0 * math.pi * frequency / SAMPLE_RATE
        fade = min(1.0, time / 0.25) * min(1.0, (duration - time) / 0.8)
        value = (
            math.sin(phase)
            + 0.3 * math.sin(phase * 2.0)
            + 0.1 * math.sin(phase * 0.5)
        ) * fade
        samples.append(value)
    samples.append(0.0)
    return samples


def _car_horn() -> list[float]:
    duration = 0.5
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        attack = min(1.0, time / 0.012)
        release = min(1.0, (duration - time) / 0.08)
        envelope = attack * release
        value = (
            math.sin(2.0 * math.pi * 370.0 * time)
            + math.sin(2.0 * math.pi * 466.0 * time) * 0.8
        )
        samples.append(value * envelope * 0.55)
    samples.append(0.0)
    return samples


def _dog_bark() -> list[float]:
    rng = random.Random(9401)
    count = int(SAMPLE_RATE * 0.55)
    samples: list[float] = [0.0] * count
    for offset, gain in [(0.0, 1.0), (0.30, 0.82)]:
        start = int(offset * SAMPLE_RATE)
        length = int(SAMPLE_RATE * 0.2)
        lowpass = 0.0
        for index in range(length):
            time = index / SAMPLE_RATE
            attack = min(1.0, time / 0.004)
            envelope = attack * math.exp(-time * 15.0)
            lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.18
            voice = math.sin(2.0 * math.pi * (170.0 - 40.0 * time) * time)
            if start + index < count:
                samples[start + index] += (voice * 0.7 + lowpass * 0.5) * envelope * gain
    return samples


def _rain_loop() -> list[float]:
    duration = 8.0
    count = int(SAMPLE_RATE * duration)
    hiss = _circular_noise(count, 9501, 0.32)
    rumble = _circular_noise(count, 9502, 0.015)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        swell = 0.85 + 0.15 * math.sin(2.0 * math.pi * 3.0 * time / duration)
        samples.append((hiss[index] * 0.62 + rumble[index] * 0.9) * swell)
    return samples


def _thunder() -> list[float]:
    duration = 4.0
    count = int(SAMPLE_RATE * duration)
    rumble = _circular_noise(count, 9601, 0.008)
    crack = _circular_noise(count, 9602, 0.2)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        fade = min(1.0, time / 0.08) * min(1.0, (duration - time) / 1.2)
        swell = math.exp(-time * 0.9) * (0.65 + 0.35 * math.sin(2.0 * math.pi * 0.7 * time))
        value = rumble[index] * 3.2 * swell + crack[index] * 0.28 * math.exp(-time * 5.0)
        value += math.sin(2.0 * math.pi * 32.0 * time) * 0.22 * math.exp(-time * 1.2)
        samples.append(value * fade)
    return samples


# --- Radio station -----------------------------------------------------------
#
# The station's output is original synthesis, like the rest of the prototype
# set: a warm four-chord pad, an eighth-note bass, a delayed lead, compact
# drums, and a quiet tape hiss. Each track runs a fixed sixteen bars so the
# file length is deterministic, and the station ident sits between tracks.


def _midi_hz(note: int) -> float:
    return 440.0 * (2.0 ** ((note - 69) / 12.0))


def _music_voice(
    frequency: float,
    duration: float,
    attack: float,
    sustain: float,
    release: float,
    partials: list[tuple[float, float]],
    amplitude: float,
    vibrato_hz: float = 0.0,
    vibrato_depth: float = 0.0,
) -> list[float]:
    """A single ADSR-synthesized note.

    The sustain level is reached through a fixed 0.18 s decay, so pads and
    plucks can share one short helper.
    """
    count = max(1, int(SAMPLE_RATE * duration))
    normalize = sum(gain for _, gain in partials) or 1.0
    samples: list[float] = []
    release_start = duration - release
    for index in range(count):
        time = index / SAMPLE_RATE
        if time < attack:
            envelope = time / attack
        elif time < attack + 0.18:
            blend = (time - attack) / 0.18
            envelope = 1.0 + (sustain - 1.0) * blend
        elif time < release_start:
            envelope = sustain
        elif time < duration:
            envelope = sustain * (1.0 - (time - release_start) / release)
        else:
            envelope = 0.0
        phase = 2.0 * math.pi * frequency * time
        if vibrato_depth > 0.0:
            phase += vibrato_depth * math.sin(2.0 * math.pi * vibrato_hz * time)
        value = 0.0
        for harmonic, gain in partials:
            value += gain * math.sin(phase * harmonic)
        samples.append(value / normalize * envelope * amplitude)
    return samples


def _music_kick(seed: int) -> list[float]:
    rng = random.Random(seed)
    duration = 0.30
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    phase = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        frequency = 44.0 + 78.0 * math.exp(-time * 23.0)
        phase += 2.0 * math.pi * frequency / SAMPLE_RATE
        envelope = math.exp(-time * 8.5)
        click = rng.uniform(-1.0, 1.0) * math.exp(-time * 90.0) * 0.22
        samples.append((math.sin(phase) + click) * envelope)
    return samples


def _music_snare(seed: int) -> list[float]:
    rng = random.Random(seed)
    duration = 0.20
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        noise = rng.uniform(-1.0, 1.0)
        lowpass += (noise - lowpass) * 0.42
        band = noise - lowpass
        envelope = math.exp(-time * 17.0)
        body = math.sin(2.0 * math.pi * 188.0 * time) * math.exp(-time * 26.0) * 0.32
        samples.append((band * 0.7 + body) * envelope)
    return samples


def _music_hat(seed: int) -> list[float]:
    rng = random.Random(seed)
    duration = 0.055
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.1
        envelope = math.exp(-time * 58.0)
        samples.append((rng.uniform(-1.0, 1.0) - lowpass) * 0.24 * envelope)
    return samples


def _music_rim(seed: int) -> list[float]:
    rng = random.Random(seed)
    duration = 0.09
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        envelope = math.exp(-time * 44.0)
        tone = math.sin(2.0 * math.pi * 1620.0 * time) * 0.6
        noise = rng.uniform(-1.0, 1.0) * 0.4
        samples.append((tone + noise) * envelope)
    return samples


def _music_brush(seed: int) -> list[float]:
    rng = random.Random(seed)
    duration = 0.16
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    lowpass = 0.0
    for index in range(count):
        time = index / SAMPLE_RATE
        lowpass += (rng.uniform(-1.0, 1.0) - lowpass) * 0.24
        envelope = math.exp(-time * 21.0)
        samples.append(lowpass * 0.5 * envelope)
    return samples


def _music_anvil(seed: int) -> list[float]:
    """A short inharmonic clank used by KILN FM's works-yard percussion."""
    rng = random.Random(seed)
    duration = 0.34
    count = int(SAMPLE_RATE * duration)
    samples: list[float] = []
    for index in range(count):
        time = index / SAMPLE_RATE
        envelope = math.exp(-time * 15.0)
        ring = (
            math.sin(2.0 * math.pi * 412.0 * time) * 0.40
            + math.sin(2.0 * math.pi * 739.0 * time) * 0.30
            + math.sin(2.0 * math.pi * 1187.0 * time) * 0.22
            + math.sin(2.0 * math.pi * 1663.0 * time) * 0.12
        )
        strike = rng.uniform(-1.0, 1.0) * math.exp(-time * 70.0) * 0.45
        samples.append((ring + strike) * envelope)
    return samples


def _radio_track(
    bpm: float,
    chords: list[dict],
    bass_pattern: list,
    lead_pattern: list,
    style: str,
    seed: int,
) -> list[float]:
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    total_seconds = bars * bar + 2.4
    samples = [0.0] * int(SAMPLE_RATE * total_seconds)
    lead = [0.0] * len(samples)
    works = style == "works"
    bass_partials = [(1.0, 1.0), (2.0, 0.42), (3.0, 0.22)] if works else [
        (1.0, 1.0), (2.0, 0.34), (3.0, 0.10)
    ]
    lead_partials = [(1.0, 1.0), (2.0, 0.42), (3.0, 0.26), (4.0, 0.14)] if works else [
        (1.0, 1.0), (3.0, 0.14), (5.0, 0.04)
    ]

    for bar_index in range(bars):
        start = bar_index * bar
        chord = chords[(bar_index // 2) % len(chords)]
        if bar_index % 2 == 0:
            for note in chord["pad"]:
                voice = _music_voice(
                    _midi_hz(note),
                    bar * 2.0,
                    1.1,
                    0.62,
                    0.9,
                    [(1.0, 1.0), (2.0, 0.2), (3.0, 0.05)],
                    0.155,
                    4.9,
                    0.0018,
                )
                _mix(samples, voice, start)
        for step in range(8):
            offset = bass_pattern[step]
            if offset is None:
                continue
            note = int(chord["root"]) + int(offset)
            voice = _music_voice(
                _midi_hz(note),
                beat * 0.52,
                0.006,
                0.24,
                beat * 0.42,
                bass_partials,
                0.32 if works else 0.30,
            )
            _mix(samples, voice, start + step * beat * 0.5)
        scale = sorted(chord["pad"])
        scale += [note + 12 for note in sorted(chord["pad"])]
        for step in range(8):
            index = lead_pattern[step]
            if index is None:
                continue
            note = scale[index % len(scale)] + 12
            voice = _music_voice(
                _midi_hz(note),
                beat * 0.58,
                0.012,
                0.2,
                beat * 0.52,
                lead_partials,
                0.080 if works else 0.075,
                5.6,
                0.0022,
            )
            _mix(lead, voice, start + step * beat * 0.5)

        kick = _music_kick(seed + bar_index)
        snare = _music_brush(seed + bar_index) if style == "brush" else _music_snare(seed + bar_index)
        hat = _music_hat(seed + 17 + bar_index)
        if style == "drive":
            for index in range(4):
                _mix(samples, kick, start + index * beat)
            for index in (1, 3):
                _mix(samples, snare, start + index * beat)
            for index in range(8):
                _mix(samples, hat, start + index * beat * 0.5, 0.55 if index % 2 else 0.9)
        elif style == "brush":
            for index in (0, 2):
                _mix(samples, kick, start + index * beat, 0.75)
            for index in (1, 3):
                _mix(samples, snare, start + index * beat, 0.52)
            for index in range(4):
                _mix(samples, hat, start + index * beat, 0.5)
                _mix(samples, _music_rim(seed + 31 + index), start + index * beat, 0.3)
        elif style == "works":
            for index in (0, 1.5, 2.0):
                _mix(samples, kick, start + index * beat)
            for index in (1, 3):
                _mix(samples, snare, start + index * beat, 0.86)
            for index in range(8):
                _mix(samples, hat, start + index * beat * 0.5, 0.55 if index % 2 else 0.92)
            _mix(samples, _music_anvil(seed + 71 + bar_index), start + 1.0 * beat, 0.26)
            _mix(samples, _music_anvil(seed + 73 + bar_index), start + 3.5 * beat, 0.20)
        else:
            for index in (0, 2.5):
                _mix(samples, kick, start + index * beat)
            for index in (1, 3):
                _mix(samples, snare, start + index * beat, 0.8)
            for index in range(8):
                _mix(samples, hat, start + index * beat * 0.5, 0.62 if index % 2 else 0.95)
            _mix(samples, _music_rim(seed + 41), start + 2.75 * beat, 0.42)

    for delay, gain in [(beat * 0.75, 0.30), (beat * 1.5, 0.17), (beat * 2.25, 0.085)]:
        offset = int(delay * SAMPLE_RATE)
        for index in range(len(lead) - offset):
            samples[offset + index] += lead[index] * gain

    # Four bars of fade-in keeps the pad swell under dialogue; the release
    # tail lands inside the last seconds so the ident is never clipped.
    fade_in = int(0.6 * SAMPLE_RATE)
    for index in range(fade_in):
        samples[index] *= index / fade_in
    fade_out = int(2.0 * SAMPLE_RATE)
    release_count = int(total_seconds * SAMPLE_RATE)
    for index in range(fade_out):
        position = release_count - fade_out + index
        if 0 <= position < len(samples):
            samples[position] *= 1.0 - index / fade_out
    hiss = random.Random(seed + 53)
    lowpass = 0.0
    for index in range(len(samples)):
        lowpass += (hiss.uniform(-1.0, 1.0) - lowpass) * 0.05
        samples[index] += lowpass * 0.0035
    for index in range(len(samples)):
        samples[index] = math.tanh(samples[index] * 1.2) * 0.9
    return samples


def _radio_ident() -> list[float]:
    """Station imaging: tuning sweep, tuning static, and a three-note signature."""
    duration = 4.8
    count = int(SAMPLE_RATE * duration)
    samples = [0.0] * count
    rng = random.Random(7701)
    lowpass = 0.0
    sweep_phase = 2.0 * math.pi * 520.0
    for index in range(count):
        time = index / SAMPLE_RATE
        static = rng.uniform(-1.0, 1.0)
        lowpass += (static - lowpass) * 0.28
        hiss = lowpass
        if 0.0 <= time < 0.9:
            blend = time / 0.9
            frequency = 520.0 + 300.0 * blend
            sweep_phase += 2.0 * math.pi * frequency / SAMPLE_RATE
            samples[index] += math.sin(sweep_phase) * 0.12 * (1.0 - blend)
        samples[index] += hiss * 0.05 * min(1.0, time * 8.0) * max(0.0, 1.0 - time / 1.1)
    for offset, note, gain in [
        (0.95, 81, 0.24),
        (1.30, 84, 0.20),
        (1.65, 88, 0.18),
        (0.60, 45, 0.20),
    ]:
        voice = _music_voice(
            _midi_hz(note),
            3.6,
            0.02,
            0.5,
            2.4,
            [(1.0, 1.0), (2.01, 0.42), (3.99, 0.18), (6.9, 0.06)],
            1.0,
        )
        _mix(samples, voice, offset, gain)
    fade = int(0.12 * SAMPLE_RATE)
    for index in range(fade):
        samples[index] *= index / fade
        samples[len(samples) - 1 - index] *= index / fade
    return samples


def _kiln_ident() -> list[float]:
    """KILN FM imaging: lower tuning sweep, yard static, anvil hits, minor triad."""
    duration = 5.0
    count = int(SAMPLE_RATE * duration)
    samples = [0.0] * count
    rng = random.Random(7702)
    lowpass = 0.0
    sweep_phase = 2.0 * math.pi * 760.0
    for index in range(count):
        time = index / SAMPLE_RATE
        static = rng.uniform(-1.0, 1.0)
        lowpass += (static - lowpass) * 0.22
        if 0.0 <= time < 1.0:
            blend = time / 1.0
            frequency = 760.0 - 380.0 * blend
            sweep_phase += 2.0 * math.pi * frequency / SAMPLE_RATE
            samples[index] += math.sin(sweep_phase) * 0.12 * (1.0 - blend)
        samples[index] += lowpass * 0.055 * min(1.0, time * 8.0) * max(0.0, 1.0 - time / 1.2)
    for offset, note, gain in [
        (0.55, 45, 0.22),
        (0.95, 52, 0.20),
        (1.32, 55, 0.18),
        (1.68, 57, 0.16),
        (0.30, 33, 0.20),
    ]:
        voice = _music_voice(
            _midi_hz(note),
            3.4,
            0.03,
            0.48,
            2.2,
            [(1.0, 1.0), (2.0, 0.48), (3.0, 0.28), (4.0, 0.16)],
            1.0,
        )
        _mix(samples, voice, offset, gain)
    for index, offset in enumerate((0.18, 0.90, 1.58, 2.30)):
        _mix(samples, _music_anvil(7710 + index), offset, 0.22)
    fade = int(0.12 * SAMPLE_RATE)
    for index in range(fade):
        samples[index] *= index / fade
        samples[len(samples) - 1 - index] *= index / fade
    return samples


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    _write_wav("footstep_1.wav", _footstep(11, 74.0), peak=0.55)
    _write_wav("footstep_2.wav", _footstep(23, 82.0), peak=0.5)
    _write_wav("footstep_3.wav", _footstep(37, 66.0), peak=0.5)
    _write_wav("engine_loop.wav", _engine_loop(), peak=0.72)
    _write_wav("engine_stall.wav", _engine_stall(), peak=0.6)
    _write_wav("engine_restart.wav", _engine_restart(), peak=0.58)
    _write_wav("ui_click.wav", _ui_click(), peak=0.45)
    _write_wav("ui_confirm.wav", _ui_confirm(), peak=0.5)
    _write_wav("cash.wav", _cash(), peak=0.55)
    _write_wav("door.wav", _door(), peak=0.55)
    _write_wav("error.wav", _error(), peak=0.4)
    _write_wav("impact.wav", _impact(), peak=0.7)
    _write_wav("melee_swing.wav", _melee_swing(), peak=0.5)
    _write_wav("melee_hit.wav", _melee_hit(), peak=0.72)
    _write_wav("melee_block.wav", _melee_block(), peak=0.6)
    _write_wav("melee_grab.wav", _melee_grab(), peak=0.5)
    _write_wav("siren_loop.wav", _siren_loop(), peak=0.55)
    _write_wav("bullet_impact.wav", _bullet_impact(), peak=0.62)
    _write_wav("flesh_hit.wav", _flesh_hit(), peak=0.68)
    _write_wav("hitmarker.wav", _hitmarker(), peak=0.42)
    _write_wav("tyre_screech.wav", _tyre_screech(), peak=0.58)
    _write_wav("skid_loop.wav", _skid_loop(), peak=0.62)
    _write_wav("tyre_roll_loop.wav", _tyre_roll_loop(), peak=0.5)
    _write_wav("car_crash.wav", _car_crash(), peak=0.78)
    _write_wav("rain_loop.wav", _rain_loop(), peak=0.52)
    _write_wav("thunder.wav", _thunder(), peak=0.82)
    _write_wav("city_day_loop.wav", _city_day_loop(), peak=0.46)
    _write_wav("city_night_loop.wav", _city_night_loop(), peak=0.4)
    _write_wav("construction_loop.wav", _construction_loop(), peak=0.5)
    _write_wav("distant_siren.wav", _distant_siren(), peak=0.5)
    _write_wav("car_horn.wav", _car_horn(), peak=0.5)
    _write_wav("construction_clank.wav", _construction_clank(9316, 1.0), peak=0.55)
    _write_wav("dog_bark.wav", _dog_bark(), peak=0.5)

    # The station's original music: sixteen-bar loops in a minor key, with a
    # fixed chord chart and deterministic drum/lead patterns so a regeneration
    # is sample-identical.
    lowline = [
        {"root": 45, "pad": (57, 60, 64, 67)},   # Am7
        {"root": 41, "pad": (53, 57, 60, 64)},   # Fmaj7
        {"root": 36, "pad": (55, 60, 64, 71)},   # Cmaj7/G
        {"root": 43, "pad": (55, 59, 62, 67)},   # G6
    ]
    _write_wav(
        "radio_lowline_nights.wav",
        _radio_track(
            92.0,
            lowline,
            [0, 0, None, 7, 0, 12, None, 7],
            [0, 2, 1, 4, 3, 1, 5, 2],
            "roll",
            1101,
        ),
        peak=0.62,
    )

    meridian = [
        {"root": 38, "pad": (50, 57, 60, 64)},    # Dm9
        {"root": 34, "pad": (46, 53, 57, 60)},    # Bbmaj7
        {"root": 43, "pad": (55, 58, 62, 65)},    # Gm7
        {"root": 45, "pad": (57, 62, 64, 67)},    # A7sus4
    ]
    _write_wav(
        "radio_meridian_glass.wav",
        _radio_track(
            114.0,
            meridian,
            [0, 0, 7, 12, 0, 12, 7, 0],
            [0, 3, 2, 5, 1, 4, 3, 6],
            "drive",
            2202,
        ),
        peak=0.62,
    )

    ash_row = [
        {"root": 40, "pad": (52, 59, 62, 67)},    # Em7
        {"root": 36, "pad": (48, 55, 59, 64)},    # Cmaj7
        {"root": 43, "pad": (55, 59, 62, 67)},    # G
        {"root": 38, "pad": (50, 57, 62, 64)},    # Dsus2
    ]
    _write_wav(
        "radio_ash_row_rain.wav",
        _radio_track(
            82.0,
            ash_row,
            [0, None, 0, 7, None, 12, 0, 7],
            [None, 0, 2, None, 3, 1, None, 4],
            "brush",
            3303,
        ),
        peak=0.62,
    )

    _write_wav("radio_sodium_ident.wav", _radio_ident(), peak=0.55)

    # KILN FM 101.9 is the second station: a harder, clankier works-yard sound
    # in E minor so the dial has a clear alternative to SODIUM FM's night drive.
    slag = [
        {"root": 40, "pad": (52, 55, 59, 64)},    # Em
        {"root": 36, "pad": (48, 55, 60, 64)},    # C
        {"root": 43, "pad": (55, 59, 62, 67)},    # G
        {"root": 38, "pad": (50, 53, 57, 62)},    # D
    ]
    _write_wav(
        "radio_slag_and_steam.wav",
        _radio_track(
            126.0,
            slag,
            [0, 0, 12, 0, 7, 0, 12, 7],
            [0, None, 2, 1, None, 4, 3, 2],
            "works",
            4404,
        ),
        peak=0.62,
    )

    gatehouse = [
        {"root": 38, "pad": (50, 53, 57, 62)},    # Dm
        {"root": 34, "pad": (46, 53, 58, 62)},    # Bb
        {"root": 41, "pad": (53, 57, 60, 65)},    # F
        {"root": 36, "pad": (48, 55, 60, 64)},    # C
    ]
    _write_wav(
        "radio_gatehouse_static.wav",
        _radio_track(
            100.0,
            gatehouse,
            [0, None, 0, 7, 0, None, 12, 7],
            [None, 0, 1, None, 2, 3, None, 1],
            "works",
            5505,
        ),
        peak=0.62,
    )

    stack_light = [
        {"root": 45, "pad": (57, 60, 64, 69)},    # Am
        {"root": 41, "pad": (53, 57, 60, 65)},    # F
        {"root": 36, "pad": (48, 55, 60, 64)},    # C
        {"root": 43, "pad": (55, 59, 62, 67)},    # G
    ]
    _write_wav(
        "radio_stack_light.wav",
        _radio_track(
            138.0,
            stack_light,
            [0, 0, 7, 12, 0, 7, 12, 7],
            [4, 2, 0, 2, 5, 4, 3, 1],
            "works",
            6606,
        ),
        peak=0.62,
    )

    _write_wav("radio_kiln_ident.wav", _kiln_ident(), peak=0.55)


if __name__ == "__main__":
    main()
