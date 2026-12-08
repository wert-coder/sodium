#!/usr/bin/env python3
"""Generate the original audio prototypes used by the slice.

Everything here is synthesized from sine waves and deterministic noise; no
third-party samples are involved. Re-run from the repo root:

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


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    _write_wav("footstep_1.wav", _footstep(11, 74.0), peak=0.55)
    _write_wav("footstep_2.wav", _footstep(23, 82.0), peak=0.5)
    _write_wav("footstep_3.wav", _footstep(37, 66.0), peak=0.5)
    _write_wav("engine_loop.wav", _engine_loop(), peak=0.72)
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


if __name__ == "__main__":
    main()
