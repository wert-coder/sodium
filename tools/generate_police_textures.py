#!/usr/bin/env python3
"""Generate the patrol, traffic, and sergeant uniform textures.

The officers share the CC0 Tevy casual walker body. Its 1024x1024 atlas is
recoloured into three police liveries while preserving the original skin,
hair, and eye texels:

    python3 tools/generate_police_textures.py

Skin and boot masks come from the LOD1 GLB's skin weights, so the script needs
no hand-painted masks: every triangle whose vertices are all dominated by a
forearm/hand/finger bone becomes exposed skin, and every triangle dominated by
a foot/toe bone becomes a black boot. Outputs land in
``game/assets/characters/police/`` and are deterministic for a given Pillow
version.

Requires Pillow (``pip install pillow``); the game itself does not.
"""

from __future__ import annotations

import json
import struct
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
WALKER_DIR = ROOT / "game" / "assets" / "third_party" / "tevy" / "casual_walker"
GLB_PATH = WALKER_DIR / "lod1.glb"
BASE_TEXTURE = WALKER_DIR / "lod1_casual-walker_color1.png"
OUTPUT_DIR = ROOT / "game" / "assets" / "characters" / "police"

SKIN_COLOR = (0.78, 0.45, 0.32)
BOOT_COLOR = (0.09, 0.09, 0.10)
PALETTES = {
    "patrol": {"shirt": (0x22, 0x34, 0x4F), "trouser": (0x11, 0x18, 0x23)},
    "traffic": {"shirt": (0x1D, 0x2C, 0x3E), "trouser": (0x11, 0x18, 0x23)},
    "sergeant": {"shirt": (0xC9, 0xD4, 0xE2), "trouser": (0x11, 0x18, 0x23)},
}

SKIN_BONES = {
    f"{bone}_{side}"
    for side in ("L", "R")
    for bone in ("forearm", "hand")
} | {
    f"{finger}_{segment:02d}_{side}"
    for side in ("L", "R")
    for finger in ("index", "middle", "pinky", "ring", "thumb")
    for segment in (1, 2, 3)
}
BOOT_BONES = {f"{bone}_{side}" for bone in ("foot", "toe") for side in ("L", "R")}


def _load_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    magic, version, length = struct.unpack("<III", data[:12])
    if magic != 0x46546C67 or version != 2:
        raise ValueError(f"{path} is not a glTF 2.0 binary")
    offset = 12
    chunks: dict[int, bytes] = {}
    while offset < length:
        chunk_length, chunk_type = struct.unpack("<II", data[offset : offset + 8])
        chunks[chunk_type] = data[offset + 8 : offset + 8 + chunk_length]
        offset += 8 + chunk_length
    return json.loads(chunks[0x4E4F534A]), chunks[0x004E4942]


def _read_accessor(gltf: dict, binary: bytes, index: int) -> list[tuple[float, ...]]:
    accessor = gltf["accessors"][index]
    view = gltf["bufferViews"][accessor["bufferView"]]
    component = accessor["componentType"]
    kind = accessor["type"]
    widths = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    formats = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
    fmt = "<" + formats[component] * widths[kind]
    size = struct.calcsize(fmt)
    stride = view.get("byteStride", size)
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    out: list[tuple[float, ...]] = []
    for i in range(accessor["count"]):
        out.append(struct.unpack_from(fmt, binary, start + i * stride))
    return out


def _triangles(
    gltf: dict, binary: bytes
) -> tuple[list[tuple[str, str, str]], list[tuple[tuple[float, float], ...]]]:
    primitive = gltf["meshes"][0]["primitives"][0]
    joints = _read_accessor(gltf, binary, primitive["attributes"]["JOINTS_0"])
    weights = _read_accessor(gltf, binary, primitive["attributes"]["WEIGHTS_0"])
    uvs = _read_accessor(gltf, binary, primitive["attributes"]["TEXCOORD_0"])
    joint_names = [
        gltf["nodes"][node]["name"] for node in gltf["skins"][0]["joints"]
    ]
    dominant: list[str] = []
    for joint_row, weight_row in zip(joints, weights):
        best = max(range(4), key=lambda i: weight_row[i])
        dominant.append(joint_names[joint_row[best]])
    if "indices" in primitive:
        indices = [
            int(row[0]) for row in _read_accessor(gltf, binary, primitive["indices"])
        ]
    else:
        indices = list(range(len(dominant)))
    if len(indices) % 3 != 0:
        raise ValueError("triangle index count is not a multiple of 3")
    bones = [
        (dominant[indices[i]], dominant[indices[i + 1]], dominant[indices[i + 2]])
        for i in range(0, len(indices), 3)
    ]
    corners = [
        (uvs[indices[i]], uvs[indices[i + 1]], uvs[indices[i + 2]])
        for i in range(0, len(indices), 3)
    ]
    return bones, corners


def _mask(
    triangles: list[tuple[str, str, str]],
    corners: list[tuple[tuple[float, float], ...]],
    bones: set[str],
    width: int,
    height: int,
) -> Image.Image:
    mask = Image.new("L", (width, height), 0)
    draw = ImageDraw.Draw(mask)
    for triangle_bones, triangle_uvs in zip(triangles, corners):
        if not all(bone in bones for bone in triangle_bones):
            continue
        points = [
            (uv[0] * width - 0.5, uv[1] * height - 0.5) for uv in triangle_uvs
        ]
        # Seam-spanning triangles would smear a mask across the whole atlas.
        if max(p[0] for p in points) - min(p[0] for p in points) > width * 0.5:
            continue
        if max(p[1] for p in points) - min(p[1] for p in points) > height * 0.5:
            continue
        draw.polygon(points, fill=255)
    return mask


def _shade(luminance: float, reference: float, low: float = 0.55, high: float = 1.35) -> float:
    return max(low, min(high, low + (high - low) * min(1.0, luminance / max(reference, 1e-4))))


def _recolour(
    base: Image.Image,
    skin_mask: Image.Image,
    boot_mask: Image.Image,
    shirt: tuple[float, float, float],
    trouser: tuple[float, float, float],
) -> Image.Image:
    width, height = base.size
    out = Image.new("RGBA", (width, height))
    source = base.load()
    target = out.load()
    skin = skin_mask.load()
    boot = boot_mask.load()
    for y in range(height):
        for x in range(width):
            r, g, b, a = source[x, y]
            if a == 0:
                target[x, y] = (0, 0, 0, 0)
                continue
            rf, gf, bf = r / 255, g / 255, b / 255
            luminance = 0.299 * rf + 0.587 * gf + 0.114 * bf
            if skin[x, y]:
                factor = _shade(luminance, 0.18, 0.55, 1.25)
                target[x, y] = (
                    min(255, int(SKIN_COLOR[0] * factor * 255)),
                    min(255, int(SKIN_COLOR[1] * factor * 255)),
                    min(255, int(SKIN_COLOR[2] * factor * 255)),
                    a,
                )
                continue
            if boot[x, y]:
                factor = _shade(luminance, 0.55, 0.45, 1.1)
                target[x, y] = (
                    min(255, int(BOOT_COLOR[0] * factor * 255)),
                    min(255, int(BOOT_COLOR[1] * factor * 255)),
                    min(255, int(BOOT_COLOR[2] * factor * 255)),
                    a,
                )
                continue
            # Keep the atlas' authored skin, hair, and near-black detail texels.
            skin_pixel = rf > 0.45 and rf > gf + 0.04 and gf > bf + 0.01
            hair_pixel = (
                rf > gf + 0.003
                and gf >= bf - 0.005
                and rf <= 0.45
                and luminance < 0.5
            )
            if skin_pixel or hair_pixel or luminance < 0.045:
                target[x, y] = (r, g, b, a)
                continue
            navy = bf > rf + 0.025 and luminance < 0.16
            colour = trouser if navy else shirt
            factor = _shade(luminance, 0.19, 0.6, 1.3)
            target[x, y] = (
                min(255, int(colour[0] * factor * 255)),
                min(255, int(colour[1] * factor * 255)),
                min(255, int(colour[2] * factor * 255)),
                a,
            )
    return out


def main() -> None:
    gltf, binary = _load_glb(GLB_PATH)
    triangles, corners = _triangles(gltf, binary)
    base = Image.open(BASE_TEXTURE).convert("RGBA")
    skin_mask = _mask(triangles, corners, SKIN_BONES, *base.size)
    boot_mask = _mask(triangles, corners, BOOT_BONES, *base.size)

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, palette in PALETTES.items():
        shirt = tuple(channel / 255 for channel in palette["shirt"])
        trouser = tuple(channel / 255 for channel in palette["trouser"])
        out = _recolour(base, skin_mask, boot_mask, shirt, trouser)
        path = OUTPUT_DIR / f"lod1_{name}.png"
        out.save(path)
        print(f"wrote {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
