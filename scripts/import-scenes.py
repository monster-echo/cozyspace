#!/usr/bin/env python3
"""治愈空间场景插画接入：校验 → 转 WebP → 出 manifest → 报体积。

用法：
  python3 scripts/import-scenes.py            # 接入 assets/scenes-in/ 里的插画
  python3 scripts/import-scenes.py --check    # 只校验随包文件与 manifest 是否一致
  python3 scripts/import-scenes.py --sample   # 在 assets/scenes-in/ 生成占位图，跑通用例

画稿约定（接入前先看）：
  - 文件名就是场景 id：study / cafe / train / seaside / sakura / snow
  - 竖屏 1080×2340 起，最长边不超过 1600；同一批保持同一画幅
  - 静态层只画「不动的东西」；雨丝、灯光呼吸、猫的呼吸仍由 SceneFx 画在图上
  - 窗、地平线等动态元素位置在 docs/asset-pipeline.md 的对照表里，画稿要照它构图
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IN_DIR = os.path.join(ROOT, "assets", "scenes-in")
OUT_DIR = os.path.join(ROOT, "entry", "src", "main", "resources", "rawfile", "scenes")
MANIFEST = os.path.join(OUT_DIR, "manifest.json")

SCENES = {
    "study": "雨夜书房",
    "cafe": "午后咖啡馆",
    "train": "秋日列车",
    "seaside": "海边小屋",
    "sakura": "樱花阳台",
    "snow": "雪夜木屋",
}
MIN_WIDTH = 1080
MAX_WIDTH = 1600
MAX_BYTES_WARN = 350 * 1024
ASPECT_RANGE = (0.38, 0.60)


def sha1(path: str) -> str:
    h = hashlib.sha1()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def find_source(scene: str) -> str | None:
    for ext in ("png", "jpg", "jpeg", "webp"):
        path = os.path.join(IN_DIR, f"{scene}.{ext}")
        if os.path.exists(path):
            return path
    return None


def sample() -> None:
    os.makedirs(IN_DIR, exist_ok=True)
    for idx, (scene, name) in enumerate(SCENES.items()):
        im = Image.new("RGB", (1080, 2340), (24 + idx * 8, 28 + idx * 6, 52 + idx * 4))
        d = ImageDraw.Draw(im)
        d.rectangle([90, 640, 990, 1600], outline=(230, 220, 200), width=6)  # 窗
        d.ellipse([780, 1500, 1040, 1760], fill=(240, 200, 120))  # 灯
        d.text((80, 120), f"{scene} placeholder", fill=(240, 240, 240))
        im.save(os.path.join(IN_DIR, f"{scene}.png"))
    print(f"已在 {IN_DIR} 生成 6 张占位图（测试用，不要随包发布）")


def check() -> int:
    if not os.path.exists(MANIFEST):
        print("缺少 manifest.json，先跑一次接入")
        return 1
    with open(MANIFEST, encoding="utf-8") as f:
        data = json.load(f)
    bad = 0
    for item in data.get("scenes", []):
        path = os.path.join(OUT_DIR, item["file"])
        if not os.path.exists(path):
            print(f"缺文件 {item['file']}")
            bad += 1
        elif sha1(path) != item["sha1"]:
            print(f"内容变了但没重新接入：{item['file']}")
            bad += 1
    extra = set(SCENES) - {item["id"] for item in data.get("scenes", [])}
    if extra:
        print(f"还没接入的场景：{', '.join(sorted(extra))}")
        bad += 1
    print("OK" if bad == 0 else f"{bad} 处问题")
    return 0 if bad == 0 else 1


def convert() -> int:
    os.makedirs(OUT_DIR, exist_ok=True)
    items = []
    total = 0
    problems = 0
    for scene, name in SCENES.items():
        src = find_source(scene)
        if not src:
            print(f"跳过 {scene}（{name}）：assets/scenes-in 里没有同名文件")
            problems += 1
            continue
        im = Image.open(src).convert("RGB")
        w, h = im.size
        if w < MIN_WIDTH:
            print(f"{scene}: 宽 {w} < {MIN_WIDTH}，会糊")
            problems += 1
        ratio = w / h
        if not (ASPECT_RANGE[0] <= ratio <= ASPECT_RANGE[1]):
            print(f"{scene}: 画幅 {w}×{h}（{ratio:.2f}）不在 {ASPECT_RANGE[0]}–{ASPECT_RANGE[1]}，竖屏会裁掉主体")
            problems += 1
        if w > MAX_WIDTH:
            im = im.resize((MAX_WIDTH, round(h * MAX_WIDTH / w)), Image.LANCZOS)
        out = os.path.join(OUT_DIR, f"{scene}.webp")
        im.save(out, "WEBP", quality=82, method=6)
        size = os.path.getsize(out)
        total += size
        if size > MAX_BYTES_WARN:
            print(f"{scene}: {size/1024:.0f} KB，超过 {MAX_BYTES_WARN//1024} KB，建议再压")
        items.append({
            "id": scene, "name": name, "file": f"{scene}.webp",
            "width": im.size[0], "height": im.size[1], "bytes": size, "sha1": sha1(out)
        })
        print(f"{scene}: {im.size[0]}×{im.size[1]}  {size/1024:.0f} KB")

    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump({"version": 1, "scenes": items}, f, ensure_ascii=False, indent=2)
    print(f"合计 {total/1024:.0f} KB，manifest: {os.path.relpath(MANIFEST, ROOT)}")
    return 0 if problems == 0 else 1


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--sample", action="store_true")
    args = ap.parse_args()
    if args.sample:
        sample()
    if args.check:
        sys.exit(check())
    sys.exit(convert())


if __name__ == "__main__":
    main()
