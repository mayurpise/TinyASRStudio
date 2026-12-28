#!/usr/bin/env python3
"""Generate a crisp 1024x1024 macOS-style app icon (Resources/AppIcon-1024.png).

Uses only Python's standard library (zlib + struct) so it runs identically on
Linux CI and fresh macOS developer machines with zero pip dependencies.
"""

import math
import os
import struct
import zlib

SIZE = 1024
OUT_PATH = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "Resources",
    "AppIcon-1024.png",
)


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def squircle_alpha(px: float, py: float, half: float, power: float = 4.2) -> float:
    """Anti-aliased macOS Big Sur-style rounded squircle SDF."""
    nx = abs(px) / half
    ny = abs(py) / half
    d = (nx**power + ny**power) ** (1.0 / power)
    # Soft ~1.5px anti-aliased outer edge
    return 1.0 - smoothstep(0.996, 1.003, d)


def capsule_dist(px: float, py: float, cx: float, half_w: float, half_h: float) -> float:
    """Signed distance to a vertical capsule centered at (cx, 0)."""
    dx = abs(px - cx)
    dy = max(0.0, abs(py) - (half_h - half_w))
    return math.hypot(dx, dy) - half_w


def write_png(path: str, width: int, height: int, rgba_rows: list[bytes]) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = b"".join(b"\x00" + row for row in rgba_rows)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def main() -> None:
    center = (SIZE - 1) * 0.5
    squircle_half = SIZE * 0.415  # standard macOS icon padding inside 1024 canvas

    # 7 balanced vertical waveform bars: (x_offset_ratio, half_height_ratio)
    bars = [
        (-0.24, 0.085),
        (-0.16, 0.145),
        (-0.08, 0.215),
        (0.00, 0.255),
        (0.08, 0.195),
        (0.16, 0.130),
        (0.24, 0.075),
    ]
    bar_half_w = SIZE * 0.024

    rows: list[bytes] = []
    for y in range(SIZE):
        row = bytearray(SIZE * 4)
        py = y - center
        ny_norm = y / (SIZE - 1)

        for x in range(SIZE):
            px = x - center
            nx_norm = x / (SIZE - 1)

            alpha = squircle_alpha(px, py, squircle_half)
            if alpha <= 0.001:
                continue

            # Rich deep-indigo -> electric-blue -> cyan diagonal gradient
            diag = clamp(0.58 * nx_norm + 0.42 * (1.0 - ny_norm))
            r = 24.0 + diag * 16.0
            g = 26.0 + diag * 112.0
            b = 88.0 + diag * 158.0

            # Soft radial highlight near top-center for tactile macOS depth
            hx = (px / squircle_half)
            hy = (py / squircle_half) + 0.42
            glow = math.exp(-(hx * hx * 1.9 + hy * hy * 2.4))
            r += glow * 32.0
            g += glow * 78.0
            b += glow * 92.0

            # Subtle inner specular ring near squircle rim
            rn = ((abs(px) / squircle_half) ** 4.2 + (abs(py) / squircle_half) ** 4.2) ** (1.0 / 4.2)
            rim = smoothstep(0.955, 0.992, rn) * (1.0 - smoothstep(0.992, 1.0, rn))
            rim_light = rim * (0.28 + 0.30 * (1.0 - ny_norm))
            r += rim_light * 180.0
            g += rim_light * 215.0
            b += rim_light * 255.0

            # Ambient halo behind waveform bars
            min_d = 1e9
            for cx_ratio, hh_ratio in bars:
                d = capsule_dist(px, py, cx_ratio * SIZE, bar_half_w, hh_ratio * SIZE)
                if d < min_d:
                    min_d = d

            halo = math.exp(-max(0.0, min_d) / (SIZE * 0.048)) * 0.30
            r += halo * 60.0
            g += halo * 195.0
            b += halo * 255.0

            # Crisp white-to-ice-cyan foreground waveform bars
            bar_a = 1.0 - smoothstep(-1.2, 1.6, min_d)
            if bar_a > 0.0:
                bt = clamp((py + SIZE * 0.25) / (SIZE * 0.5))
                br = 250.0 - bt * 26.0
                bg = 253.0 - bt * 8.0
                bb = 255.0
                r = r * (1.0 - bar_a) + br * bar_a
                g = g * (1.0 - bar_a) + bg * bar_a
                b = b * (1.0 - bar_a) + bb * bar_a

            idx = x * 4
            row[idx] = int(clamp(r, 0.0, 255.0))
            row[idx + 1] = int(clamp(g, 0.0, 255.0))
            row[idx + 2] = int(clamp(b, 0.0, 255.0))
            row[idx + 3] = int(clamp(alpha * 255.0, 0.0, 255.0))

        rows.append(bytes(row))

    write_png(OUT_PATH, SIZE, SIZE, rows)
    print(f"Generated {OUT_PATH} ({SIZE}x{SIZE}, {os.path.getsize(OUT_PATH)} bytes)")


if __name__ == "__main__":
    main()
