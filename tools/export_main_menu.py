"""从定稿的可见图层导出 Godot 菜单素材并打印基准画布坐标。"""
from collections import deque
import glob
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter
from psd_tools import PSDImage

OUT = Path(__file__).resolve().parents[1] / "game/assets/sprites/ui/main_menu"
SIZE = (1323, 959)
TEXT = {51, 52, 53, 54, 55, 57}
NAMES = ["title_logo_huayuanlu_b1", "btn_start_game", "btn_continue", "btn_settings"]


def resolve_blend(backdrop, target, isolated, mask):
    """将 PSD 的背景依赖混合换算为给定底色上的直通 alpha，保留真实图层覆盖范围。"""
    base = np.asarray(backdrop.convert("RGB"), dtype=np.float64)
    final = np.asarray(target, dtype=np.float64)
    rgba = np.array(isolated.convert("RGBA"))
    delta = final[mask] - base[mask]
    # Overlay 及 Lanczos 的边缘可能超出单独缩放 alpha 能表达的色域。
    minimum = np.where(delta >= 0, delta / np.maximum(255 - base[mask], 1),
                       -delta / np.maximum(base[mask], 1)).max(axis=1)
    alpha = np.maximum(rgba[mask, 3], np.ceil(255 * minimum)).clip(1, 255)
    rgba[mask, :3] = np.rint(base[mask] + 255 * delta / alpha[:, None]).clip(0, 255)
    rgba[mask, 3] = alpha
    return Image.fromarray(rgba)


def export():
    psd = PSDImage.open(glob.glob(r'C:\Users\乔凡\Downloads\IMG_32*.psd')[0])
    visible = {i for i, layer in enumerate(psd) if layer.visible}
    preview = np.asarray(psd.composite().convert("RGB")).min(axis=2)
    # 白边散点都很浅。先定位外框深色区域，再从四角外侧漫水识别因画布微倾残留的白边并向内裁净。
    frame = Image.fromarray((preview < 200).astype("uint8")).filter(ImageFilter.MaxFilter(9))
    left, top, right, bottom = Image.fromarray((np.asarray(frame) * (preview < 255)).astype("uint8")).getbbox()
    sub = preview[top:bottom, left:right] >= 160
    height, width = sub.shape
    exterior = np.zeros_like(sub)
    queue = deque()
    for x in range(width):
        if sub[0, x]:
            exterior[0, x] = True
            queue.append((0, x))
        if sub[height - 1, x]:
            exterior[height - 1, x] = True
            queue.append((height - 1, x))
    for y in range(1, height - 1):
        if sub[y, 0]:
            exterior[y, 0] = True
            queue.append((y, 0))
        if sub[y, width - 1]:
            exterior[y, width - 1] = True
            queue.append((y, width - 1))
    while queue:
        y, x = queue.popleft()
        for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
            if 0 <= ny < height and 0 <= nx < width and sub[ny, nx] and not exterior[ny, nx]:
                exterior[ny, nx] = True
                queue.append((ny, nx))
    l, t, r, b = 0, 0, width, height
    while True:
        changed = False
        if exterior[t, l:r].any():
            t += 1
            changed = True
        if exterior[b - 1, l:r].any():
            b -= 1
            changed = True
        if exterior[t:b, l].any():
            l += 1
            changed = True
        if exterior[t:b, r - 1].any():
            r -= 1
            changed = True
        if not changed:
            break
    # 再内收 2px 切掉最外圈抗锯齿泛白边。
    crop = (left + l + 2, top + t + 2, left + r - 2, top + b - 2)
    print("crop_box", crop, flush=True)
    OUT.mkdir(parents=True, exist_ok=True)

    def mapped(indices):
        layers = {psd[i] for i in indices}
        image = psd.composite(viewport=crop, layer_filter=layers.__contains__)
        return image.resize(SIZE, Image.Resampling.LANCZOS)

    background = mapped(visible - TEXT - {60}).convert("RGB")
    dust = mapped({60})
    lettering = mapped(TEXT)
    target = psd.composite().convert("RGB").crop(crop).resize(SIZE, Image.Resampling.LANCZOS)
    text_mask = np.asarray(lettering.getchannel("A")) > 0
    dust_mask = np.asarray(dust.getchannel("A")) > 0
    # 无前景处的 PSD 保存预览即美术软件合成的干净原底色。
    background.paste(target, mask=Image.fromarray(~(text_mask | dust_mask)))
    background.save(OUT / "bg_main_menu.png")
    dust = resolve_blend(background, target, dust, dust_mask & ~text_mask)
    dust.save(OUT / "fx_dust_motes.png")
    under_text = Image.alpha_composite(background.convert("RGBA"), dust)
    lettering = resolve_blend(under_text, target, lettering, text_mask)
    assert Image.alpha_composite(under_text, lettering).convert("RGB").tobytes() == target.tobytes()
    alpha = np.asarray(lettering.getchannel("A"))
    rows = np.flatnonzero(alpha.any(axis=1))
    bands = np.split(rows, np.flatnonzero(np.diff(rows) > 1) + 1)
    if len(bands) != len(NAMES):
        raise ValueError(f"Expected four text bands, got {len(bands)}")
    for name, band in zip(NAMES, bands):
        y, bottom = int(band[0]), int(band[-1]) + 1
        cols = np.flatnonzero(alpha[y:bottom].any(axis=0))
        x, right = int(cols[0]), int(cols[-1]) + 1
        lettering.crop((x, y, right, bottom)).save(OUT / f"{name}.png")
        print(f"{name}: Rect2({x}, {y}, {right-x}, {bottom-y})")


if __name__ == "__main__":
    export()
