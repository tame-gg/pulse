#!/usr/bin/env python3
"""Generate Pulse app icons and menu bar assets."""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
APPICON = ROOT / "Pulse" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset"


def png_chunk(tag: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path: Path, size: int, rgba: list[tuple[int, int, int, int]]) -> None:
    raw = bytearray()
    for y in range(size):
        raw.append(0)
        for x in range(size):
            raw.extend(rgba[y * size + x])
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    data = b"".join(
        [
            b"\x89PNG\r\n\x1a\n",
            png_chunk(b"IHDR", ihdr),
            png_chunk(b"IDAT", zlib.compress(bytes(raw), 9)),
            png_chunk(b"IEND", b""),
        ]
    )
    path.write_bytes(data)


def draw_icon(size: int) -> list[tuple[int, int, int, int]]:
    pixels: list[tuple[int, int, int, int]] = []
    cx = cy = size / 2
    radius = size * 0.42
    corner = size * 0.18
    core = size * 0.16

    for y in range(size):
        for x in range(size):
            # Rounded square outer die
            dx = abs(x + 0.5 - cx)
            dy = abs(y + 0.5 - cy)
            half = radius
            # Approximate rounded rect SDF
            qx = max(dx - (half - corner), 0)
            qy = max(dy - (half - corner), 0)
            dist = math.hypot(qx, qy) - corner

            # Soft green accent core
            core_dist = math.hypot(x + 0.5 - cx, y + 0.5 - cy) - core

            # Tick marks
            tick = 0
            if abs(x + 0.5 - cx) < size * 0.04 and (dy > half * 0.78 and dy < half * 1.05):
                tick = 1
            if abs(y + 0.5 - cy) < size * 0.04 and (dx > half * 0.78 and dx < half * 1.05):
                tick = 1

            if dist < 0:
                # Outer shell
                t = max(0.0, min(1.0, 1 + dist / (size * 0.03)))
                edge = 1 if dist > -size * 0.045 else 0
                if core_dist < 0:
                    g = int(140 + 40 * (1 + core_dist / max(core, 1)))
                    pixels.append((48, min(210, g), 110, 255))
                elif edge:
                    pixels.append((36, 42, 48, int(255 * t)))
                else:
                    base = 245 if size >= 128 else 230
                    pixels.append((base, base, base, int(255 * t)))
            elif tick:
                pixels.append((36, 42, 48, 255))
            else:
                pixels.append((0, 0, 0, 0))
    return pixels


def main() -> None:
    APPICON.mkdir(parents=True, exist_ok=True)
    specs = [
        ("icon_16x16.png", 16),
        ("diana.k@example.org", 32),
        ("icon_32x32.png", 32),
        ("ivan.p@example.net", 64),
        ("icon_128x128.png", 128),
        ("wendy.h@example.net", 256),
        ("icon_256x256.png", 256),
        ("frank.g@example.org", 512),
        ("icon_512x512.png", 512),
        ("alice.j@example.com", 1024),
    ]
    for name, size in specs:
        write_png(APPICON / name, size, draw_icon(size))
        print(f"wrote {name}")


if __name__ == "__main__":
    main()
