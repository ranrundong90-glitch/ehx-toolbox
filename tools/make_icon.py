import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = r"C:\Users\冉润东\Documents\deepseek-harness\default-workspace\EHXToolbox-iOS\Resources\Assets.xcassets\AppIcon.appiconset"
S = 1024


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def make_bg():
    c_tl = (255, 176, 216)
    c_br = (222, 46, 132)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    t = ((xx / (S - 1)) * 0.45 + (yy / (S - 1)) * 0.55)
    t = np.clip(t, 0, 1)
    img = np.zeros((S, S, 3), dtype=np.float32)
    for i in range(3):
        img[:, :, i] = c_tl[i] + (c_br[i] - c_tl[i]) * t
    base = Image.fromarray(img.astype(np.uint8), "RGB").convert("RGBA")

    # 右下角紫色光晕
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([S * 0.45, S * 0.45, S * 1.25, S * 1.25], fill=(124, 77, 255, 120))
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.18))
    base = Image.alpha_composite(base, glow)

    # 左上高光
    hl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hl)
    hd.ellipse([-S * 0.35, -S * 0.45, S * 0.55, S * 0.45], fill=(255, 255, 255, 70))
    hl = hl.filter(ImageFilter.GaussianBlur(S * 0.16))
    return Image.alpha_composite(base, hl)


def font(path_list, size):
    for p in path_list:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                continue
    return ImageFont.load_default()


ARIAL_BD = [r"C:\Windows\Fonts\arialbd.ttf", r"C:\Windows\Fonts\Arial Bold.ttf"]
SEGOE_BD = [r"C:\Windows\Fonts\segoeuib.ttf"]
MSYH_BD = [r"C:\Windows\Fonts\msyhbd.ttc"]

canvas = make_bg()

# 阴影
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(shadow)
box = [S * 0.185, S * 0.185, S * 0.815, S * 0.815]
sd.rounded_rectangle([box[0], box[1] + S * 0.02, box[2], box[3] + S * 0.02],
                     radius=S * 0.16, fill=(120, 10, 70, 110))
shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.035))
canvas = Image.alpha_composite(canvas, shadow)

# 白色卡片
card = Image.new("RGBA", (S, S), (0, 0, 0, 0))
cd = ImageDraw.Draw(card)
cd.rounded_rectangle(box, radius=S * 0.16, fill=(255, 255, 255, 246))
canvas = Image.alpha_composite(canvas, card)

draw = ImageDraw.Draw(canvas)

# EHX
f_ehx = font(ARIAL_BD + SEGOE_BD, 300)
text = "EHX"
bbox = draw.textbbox((0, 0), text, font=f_ehx)
tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
target_w = S * 0.44
if tw > target_w:
    size = int(300 * target_w / tw)
    f_ehx = font(ARIAL_BD + SEGOE_BD, size)
    bbox = draw.textbbox((0, 0), text, font=f_ehx)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]

cx = S / 2
cy = S * 0.435
draw.text((cx - tw / 2 - bbox[0], cy - th / 2 - bbox[1]), text, font=f_ehx, fill=(226, 58, 142, 255))

# 卡片内分隔线
line_y = S * 0.585
draw.rounded_rectangle([S * 0.345, line_y, S * 0.655, line_y + S * 0.008],
                       radius=S * 0.004, fill=(226, 58, 142, 60))

# TOOLBOX
f_sub = font(ARIAL_BD + SEGOE_BD, int(S * 0.062))
sub = "T O O L B O X"
sb = draw.textbbox((0, 0), sub, font=f_sub)
sw, sh = sb[2] - sb[0], sb[3] - sb[1]
draw.text((cx - sw / 2 - sb[0], S * 0.645 - sh / 2 - sb[1]), sub, font=f_sub,
          fill=(226, 58, 142, 200))



# 导出
base = canvas.convert("RGB")
base.save(os.path.join(OUT, "icon-1024.png"), "PNG")

sizes = {
    "icon-20@2x.png": 40, "icon-20@3x.png": 60,
    "icon-29@2x.png": 58, "icon-29@3x.png": 87,
    "icon-40@2x.png": 80, "icon-40@3x.png": 120,
    "icon-60@2x.png": 120, "icon-60@3x.png": 180,
}
for name, px in sizes.items():
    base.resize((px, px), Image.LANCZOS).save(os.path.join(OUT, name), "PNG")

print("done")
for f in sorted(os.listdir(OUT)):
    print(f, os.path.getsize(os.path.join(OUT, f)))
