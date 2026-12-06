"""DMG 창 배경 그리기: 아이콘의 '소리 막대'가 왼→오로 커지며 화살표가 된다. 무지갯빛은 아이콘 유리 테두리에서.
사용: python3 background.py <출력폴더>  → background.png(1x), background@2x.png
"""
import math, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 660, 420          # 창 크기 (포인트)
S = 2                    # @2x 로 그린 뒤 줄인다
APP_X, APPS_X, ICON_Y = 175, 485, 200   # 아이콘 가운데 (dmg_settings.py 와 맞출 것)
out = sys.argv[1] if len(sys.argv) > 1 else "."

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))
# 아이콘 테두리의 무지갯빛: 청록 → 하늘 → 보라 → 분홍
STOPS = [(0.0, (64, 196, 190)), (0.35, (92, 150, 235)), (0.7, (160, 110, 230)), (1.0, (236, 120, 170))]
def iris(t):
    t = max(0.0, min(1.0, t))
    for (t0, c0), (t1, c1) in zip(STOPS, STOPS[1:]):
        if t <= t1: return lerp(c0, c1, (t - t0) / (t1 - t0))
    return STOPS[-1][1]

w, h = W * S, H * S
# 1) 젖빛 유리 바탕: 위는 밝고 아래로 아주 살짝 차가운 회색
bg = Image.new("RGB", (w, h))
px = bg.load()
for y in range(h):
    c = lerp((246, 247, 249), (228, 232, 237), y / h)
    for x in range(w): px[x, y] = c

# 2) 무지갯빛 빛 번짐 (오른쪽 위, 왼쪽 아래) — 아주 은은하게
glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
g = ImageDraw.Draw(glow)
g.ellipse((w * 0.62, -h * 0.45, w * 1.25, h * 0.45), fill=iris(0.75) + (70,))
g.ellipse((-w * 0.25, h * 0.6, w * 0.35, h * 1.35), fill=iris(0.05) + (60,))
glow = glow.filter(ImageFilter.GaussianBlur(120 * S))
bg = Image.alpha_composite(bg.convert("RGBA"), glow)

# 3) 아이콘 자리 아래 부드러운 그림자 받침 (두 아이콘이 '놓이는' 자리)
pad = Image.new("RGBA", (w, h), (0, 0, 0, 0))
p = ImageDraw.Draw(pad)
for cx in (APP_X, APPS_X):
    p.ellipse(((cx - 62) * S, (ICON_Y + 52) * S, (cx + 62) * S, (ICON_Y + 70) * S), fill=(40, 50, 60, 38))
pad = pad.filter(ImageFilter.GaussianBlur(9 * S))
bg = Image.alpha_composite(bg, pad)

# 4) 화살표: 소리 막대가 점점 커지다 화살촉으로
arrow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
a = ImageDraw.Draw(arrow)
x0, x1 = APP_X + 92, APPS_X - 104          # 막대 구간
n = 9
bar_w = 5 * S
for i in range(n):
    t = i / (n - 1)
    x = (x0 + (x1 - x0) * t) * S
    amp = (6 + 22 * math.sin(math.pi * (0.15 + 0.7 * t)) * (0.55 + 0.45 * t)) * S   # 가운데·오른쪽이 크다
    col = iris(t * 0.85) + (int(150 + 105 * t),)
    a.rounded_rectangle((x - bar_w / 2, ICON_Y * S - amp, x + bar_w / 2, ICON_Y * S + amp), radius=bar_w / 2, fill=col)
# 화살촉 (둥근 끝의 굵은 꺾쇠)
tip_x = (x1 + 30) * S
arm = 18 * S
col = iris(1.0) + (255,)
for dy in (-1, 1):
    a.line([(tip_x - arm, ICON_Y * S + dy * arm), (tip_x, ICON_Y * S)], fill=col, width=6 * S, joint="curve")
    a.ellipse((tip_x - arm - 3 * S, ICON_Y * S + dy * arm - 3 * S, tip_x - arm + 3 * S, ICON_Y * S + dy * arm + 3 * S), fill=col)
a.ellipse((tip_x - 3 * S, ICON_Y * S - 3 * S, tip_x + 3 * S, ICON_Y * S + 3 * S), fill=col)
# 은은한 빛(아래 깔기)
halo = arrow.filter(ImageFilter.GaussianBlur(10 * S))
halo.putalpha(halo.getchannel("A").point(lambda v: v * 35 // 100))   # 은은하게만
bg = Image.alpha_composite(bg, halo)
bg = Image.alpha_composite(bg, arrow)

# 5) 안내 문구
d = ImageDraw.Draw(bg)
font = ImageFont.truetype("/System/Library/Fonts/AppleSDGothicNeo.ttc", 15 * S, index=0)
msg = "Aide를 Applications 폴더로 끌어다 놓으세요"
tw = d.textlength(msg, font=font)
d.text(((w - tw) / 2, 330 * S), msg, font=font, fill=(104, 112, 120, 255))

# 6) 아주 고운 질감 (평평한 그라데이션 띠 방지)
random.seed(7)
noise = Image.effect_noise((w, h), 6).convert("L")
bg = Image.composite(bg, Image.alpha_composite(bg, Image.new("RGBA", (w, h), (255, 255, 255, 6))), noise.point(lambda v: 255 if v > 128 else 0))

bg = bg.convert("RGB")
bg.save(f"{out}/background@2x.png")
bg.resize((W, H), Image.LANCZOS).save(f"{out}/background.png")
print("배경 완료", f"{out}/background.png", f"{out}/background@2x.png")
