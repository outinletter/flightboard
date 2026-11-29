# Builds App Store marketing screenshots (1206x2622) from raw iPhone captures in app-store/screenshots/.
from PIL import Image, ImageDraw, ImageFont
import os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'screenshots')
FONT = '/System/Library/Fonts/AppleSDGothicNeo.ttc'
W, H = 1206, 2622
BG, PEACH, MINT, VALUE, LABEL = (15, 28, 54), (242, 210, 174), (180, 224, 232), (242, 245, 251), (169, 187, 218)
SHOTS = [
    ('raw-8222.png', 'FLIGHT BOARD', '공항 전광판 그대로', '공항별 출발·도착을 숫자가 넘어가는 보드로'),
    ('raw-8223.png', 'FLIGHT DETAIL', '편명 하나로 한눈에', '출발·도착, 소요 시간, 기종, 운항 요일까지'),
    ('raw-8224.png', 'REGION', '지역별로 골라 보기', '대한민국부터 아시아·미주·유럽까지'),
    ('raw-8225.png', 'OFFLINE', '인터넷 없이, 추적 없이', '시간표 내장 · 개인정보 수집 없음'),
]
def font(size, idx): return ImageFont.truetype(FONT, size, index=idx)
def centered(draw, y, text, f, fill, spacing=0):
    w = draw.textlength(text, font=f) + spacing * (len(text) - 1)
    x = (W - w) / 2
    if spacing:
        for ch in text:
            draw.text((x, y), ch, font=f, fill=fill); x += draw.textlength(ch, font=f) + spacing
    else:
        draw.text((x, y), text, font=f, fill=fill)
for i, (src, eyebrow, title, sub) in enumerate(SHOTS, 1):
    canvas = Image.new('RGB', (W, H), BG)
    d = ImageDraw.Draw(canvas)
    centered(d, 150, eyebrow, font(34, 6), MINT, spacing=8)
    centered(d, 218, title, font(92, 6), PEACH)
    centered(d, 350, sub, font(46, 2), LABEL)
    shot = Image.open(os.path.join(D, src)).convert('RGB')
    top = 480
    sh = H - top - 70
    sw = round(shot.width * sh / shot.height)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    mask = Image.new('L', (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius=70, fill=255)
    x = (W - sw) // 2
    d.rounded_rectangle((x - 6, top - 6, x + sw + 5, top + sh + 5), radius=76, fill=(47, 72, 112))
    canvas.paste(shot, (x, top), mask)
    out = os.path.join(D, f'appstore-{i}.png')
    canvas.save(out)
    print(out, canvas.size)
