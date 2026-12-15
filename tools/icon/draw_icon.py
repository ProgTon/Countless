# Draws the Countless icon: an open ledger with a bar chart and a quill, painted like the
# game's own icons. Writes the in-game icon and the CurseForge image. Run from the repo root:
#   python3 tools/icon/draw_icon.py
# Needs Pillow (pip install pillow). The drawing is seeded, so a rerun gives the same image.
import math, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 1024
random.seed(7)

def lerp(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))

def mask_poly(points, blur=0):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).polygon([(x * S, y * S) for x, y in points], fill=255)
    return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m

def grad(c1, c2, direction=(0, 1), center=None, radial=False):
    """Full-size gradient image. Linear along direction, or radial from center."""
    img = Image.new("RGB", (S, S))
    px = img.load()
    if radial:
        cx, cy = center
        maxd = S * 0.75
        for y in range(0, S, 2):
            for x in range(0, S, 2):
                t = math.hypot(x - cx * S, y - cy * S) / maxd
                c = lerp(c1, c2, t)
                px[x, y] = c
                if x + 1 < S: px[x + 1, y] = c
                if y + 1 < S:
                    px[x, y + 1] = c
                    if x + 1 < S: px[x + 1, y + 1] = c
        return img
    dx, dy = direction
    n = math.hypot(dx, dy); dx, dy = dx / n, dy / n
    lo = min(0, dx) + min(0, dy); hi = max(0, dx) + max(0, dy)
    strip = Image.new("RGB", (256, 1))
    for i in range(256):
        strip.putpixel((i, 0), lerp(c1, c2, i / 255))
    for y in range(S):
        for x in range(0, S, 4):
            t = ((x / S) * dx + (y / S) * dy - lo) / (hi - lo)
            c = strip.getpixel((int(max(0, min(1, t)) * 255), 0))
            for k in range(4):
                if x + k < S: px[x + k, y] = c
    return img

def paint(base, layer_rgb, mask):
    base.paste(layer_rgb, (0, 0), mask)

def shadow(base, mask, offset=(0.02, 0.03), blur=0.025, strength=170):
    sh = Image.new("RGB", (S, S), (0, 0, 0))
    m = ImageChops.offset(mask, int(offset[0] * S), int(offset[1] * S)).filter(ImageFilter.GaussianBlur(blur * S))
    m = m.point(lambda v: v * strength // 255)
    base.paste(sh, (0, 0), m)

def grain(base, amount=18, scale=3):
    """Painted texture: coarse noise, softened, multiplied in."""
    small = Image.effect_noise((S // scale, S // scale), 64).resize((S, S), Image.BICUBIC)
    small = small.filter(ImageFilter.GaussianBlur(1.2))
    tex = small.point(lambda v: 255 - amount + int(v * amount / 255))
    return ImageChops.multiply(base, Image.merge("RGB", (tex, tex, tex)))

def strokes(base, mask, color, n=160, length=0.05, width=6, alpha=40):
    """Faint brush strokes inside a mask, for a hand-painted feel."""
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(n):
        x, y = random.random() * S, random.random() * S
        a = random.uniform(-0.4, 0.4)
        l = length * S * random.uniform(0.5, 1.5)
        d.line([(x, y), (x + math.cos(a) * l, y + math.sin(a) * l)], fill=color + (alpha,), width=width)
    layer = layer.filter(ImageFilter.GaussianBlur(2))
    a = ImageChops.multiply(layer.split()[3], mask)
    layer.putalpha(a)
    out = base.convert("RGBA"); out.alpha_composite(layer)
    return out.convert("RGB")

def vignette(base, strength=0.55):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).ellipse([-0.15 * S, -0.15 * S, 1.15 * S, 1.15 * S], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(S * 0.14))
    dark = Image.new("RGB", (S, S), (0, 0, 0))
    return Image.composite(base, Image.blend(base, dark, strength), m)

def light(base, center, radius, color=(255, 225, 160), strength=0.35):
    m = Image.new("L", (S, S), 0)
    cx, cy = center
    ImageDraw.Draw(m).ellipse([(cx - radius) * S, (cy - radius) * S, (cx + radius) * S, (cy + radius) * S], fill=int(255 * strength))
    m = m.filter(ImageFilter.GaussianBlur(radius * S * 0.6))
    return Image.composite(ImageChops.screen(base, Image.new("RGB", (S, S), color)), base, m)

def curve(p0, p1, p2, n=24):
    """Quadratic curve points from p0 to p2, pulled toward p1."""
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    return pts

def ink_line(d, pts, width, color):
    d.line([(x * S, y * S) for x, y in pts], fill=color, width=int(width * S), joint="curve")
    r = width * S / 2
    for x, y in (pts[0], pts[-1]):
        d.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], fill=color)

def wood_background(c1, c2):
    bg = grad(c1, c2, (0.3, 1))
    d = ImageDraw.Draw(bg)
    for i in range(40):
        y = random.random() * S
        col = lerp(c2, (0, 0, 0), random.uniform(0.1, 0.4))
        pts = [(x, y + math.sin(x / S * 6 + i) * S * 0.01) for x in range(0, S + 32, 32)]
        d.line(pts, fill=col, width=random.randint(2, 6))
    return bg.filter(ImageFilter.GaussianBlur(3))

PARCH_LIGHT, PARCH_DARK = (246, 228, 182), (196, 158, 98)
INK = (52, 34, 26)

# --- A: open ledger with a bar chart --------------------------------------------------------
def ledger():
    img = wood_background((92, 56, 30), (40, 22, 12))
    img = light(img, (0.45, 0.35), 0.55, strength=0.25)
    # leather cover
    cover = mask_poly([(0.06, 0.24), (0.50, 0.30), (0.94, 0.24), (0.96, 0.82), (0.50, 0.88), (0.04, 0.82)])
    shadow(img, cover, (0.015, 0.03), 0.03, 200)
    paint(img, grad((122, 36, 30), (58, 14, 12), (0, 1)), cover)
    # pages: left and right, curved
    left = curve((0.10, 0.22), (0.30, 0.18), (0.50, 0.28)) + curve((0.50, 0.84), (0.30, 0.74), (0.09, 0.78))
    right = curve((0.50, 0.28), (0.70, 0.18), (0.90, 0.22)) + curve((0.91, 0.78), (0.70, 0.74), (0.50, 0.84))
    for pts, direction in ((left, (1, 0.2)), (right, (-1, 0.2))):
        m = mask_poly(pts)
        paint(img, grad(PARCH_LIGHT, PARCH_DARK, direction), m)
        img = strokes(img, m, (150, 110, 60), n=120, alpha=30)
    # page edges (stacked sheets) under each page
    d = ImageDraw.Draw(img)
    for k in range(1, 4):
        off = k * 0.008
        d.line([(x * S, (y + off) * S) for x, y in curve((0.09, 0.78), (0.30, 0.74), (0.50, 0.84))], fill=(170, 135, 85), width=3)
        d.line([(x * S, (y + off) * S) for x, y in curve((0.50, 0.84), (0.70, 0.74), (0.91, 0.78))], fill=(170, 135, 85), width=3)
    # spine shadow
    sp = Image.new("L", (S, S), 0)
    ImageDraw.Draw(sp).line([(0.5 * S, 0.27 * S), (0.5 * S, 0.85 * S)], fill=200, width=int(0.05 * S))
    sp = sp.filter(ImageFilter.GaussianBlur(0.02 * S))
    img.paste((90, 60, 30), (0, 0), sp)
    # left page: ruled rows of "numbers"
    d = ImageDraw.Draw(img)
    for r in range(7):
        y = 0.33 + r * 0.06
        sag = 0.012 * math.sin((r + 1) / 8 * math.pi)
        d.line([(0.15 * S, (y + 0.025) * S), (0.45 * S, (y + 0.04) * S)], fill=(180, 140, 90), width=3)
        x = 0.16
        for _ in range(random.randint(3, 5)):
            w = random.uniform(0.018, 0.03)
            ink_line(d, [(x, y + sag), (x + w, y + sag + 0.004)], 0.011, INK)
            x += w + 0.016
        ink_line(d, [(0.37, y + 0.012), (0.43, y + 0.016)], 0.011, (120, 30, 24))
    # right page: bar chart, rising
    base_y = 0.72
    d.line([(0.56 * S, base_y * S), (0.86 * S, (base_y - 0.02) * S)], fill=INK, width=int(0.012 * S))
    d.line([(0.56 * S, base_y * S), (0.56 * S, 0.32 * S)], fill=INK, width=int(0.012 * S))
    bars = [(0.60, 0.12, (60, 110, 60)), (0.665, 0.20, (170, 120, 40)), (0.73, 0.27, (60, 110, 60)), (0.795, 0.36, (150, 40, 32))]
    for x, h, col in bars:
        y0 = base_y - 0.005 - (x - 0.56) * 0.066
        poly = [(x, y0), (x + 0.045, y0 - 0.003), (x + 0.045, y0 - h - 0.003), (x, y0 - h)]
        m = mask_poly(poly)
        paint(img, grad(lerp(col, (255, 255, 255), 0.25), lerp(col, (0, 0, 0), 0.25), (1, 0)), m)
        d = ImageDraw.Draw(img)
        d.polygon([(px * S, py * S) for px, py in poly], outline=INK, width=4)
    # quill across the bottom right
    q = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    qd = ImageDraw.Draw(q)
    angle = math.radians(-55)
    cx, cy, L = 0.86 * S, 0.70 * S, 0.46 * S
    for i in range(60):
        t = i / 59
        px = cx + math.cos(angle) * (t - 0.5) * L
        py = cy + math.sin(angle) * (t - 0.5) * L
        w = math.sin(min(1, t * 1.3) * math.pi) * S * 0.055 * (t > 0.12)
        nx, ny = -math.sin(angle), math.cos(angle)
        col = lerp((250, 248, 240), (150, 150, 160), abs(0.5 - t))
        qd.line([(px - nx * w, py - ny * w), (px + nx * w * 0.6, py + ny * w * 0.6)], fill=col + (255,), width=int(S * 0.013))
    tip = (cx - math.cos(angle) * 0.5 * L, cy - math.sin(angle) * 0.5 * L)
    end = (cx + math.cos(angle) * 0.5 * L, cy + math.sin(angle) * 0.5 * L)
    qd.line([tip, end], fill=(90, 80, 70, 255), width=int(S * 0.008))
    qd.line([tip, (tip[0] + math.cos(angle) * S * 0.06, tip[1] + math.sin(angle) * S * 0.06)], fill=(30, 25, 25, 255), width=int(S * 0.012))
    qs = q.split()[3]
    shadow(img, qs, (0.02, 0.025), 0.02, 150)
    img = img.convert("RGBA"); img.alpha_composite(q); img = img.convert("RGB")
    return finish(img)

def finish(img):
    img = grain(img, amount=26)
    img = vignette(img, 0.5)
    # dark rim like the game's icons
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, S - 1, S - 1], outline=(10, 8, 6), width=int(S * 0.012))
    return img


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    img = ledger()
    # In game: 64x64, 32-bit uncompressed TGA (minimap button, Titan Panel, AddOns list).
    game = img.resize((64, 64), Image.LANCZOS).filter(ImageFilter.UnsharpMask(1, 60, 2))
    game.convert("RGBA").save(f"{root}/Media/icon.tga", compression=None)
    # CurseForge project image (uploaded by hand): 400x400 PNG.
    img.resize((400, 400), Image.LANCZOS).save(f"{root}/docs/images/icon-curseforge.png", optimize=True)
    print("Wrote Media/icon.tga and docs/images/icon-curseforge.png")


if __name__ == "__main__":
    main()
