#!/usr/bin/env python3
"""Composes the App Store listing pictures from the plain screenshots.

Reads   docs/screenshots/appstore/<device>/<lang>/NN-name.png
Writes  docs/screenshots/appstore/listing/<device>/<lang>/NN-name.png

Each picture is a caption, a note where the screen needs PaperTack Pro or
Apple Intelligence (App Review guideline 2.3.2), and the real screenshot,
at a size App Store Connect accepts:

  iphone-6.9  1320 x 2868   the whole screen in a plain phone outline
  ipad-13     2064 x 2752   the screen running off the bottom edge
  mac         2880 x 1800   the window running off the bottom edge

Nothing inside a screenshot is redrawn. The pictures have no transparency.
Needs Pillow.  Usage: scripts/make-listing-pictures.py [device ...]
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SHOTS = ROOT / "docs/screenshots/appstore"
OUT = SHOTS / "listing"
FONT = ROOT / "Sources/PaperTackUI/Resources/Fonts/PlusJakartaSans-Variable.ttf"

VIOLET = (117, 69, 248)      # the app's Export / Save fill
INK = (27, 31, 59)           # the app's heading colour
LAVENDER = (240, 236, 255)
WHITE = (255, 255, 255)

PRO = {"en": "With PaperTack Pro", "fr": "Avec PaperTack Pro", "es": "Con PaperTack Pro"}
AI = {
    "en": "PaperTack Pro · Needs Apple Intelligence",
    "fr": "PaperTack Pro · Nécessite Apple Intelligence",
    "es": "PaperTack Pro · Requiere Apple Intelligence",
}
SOME = {
    "en": "Some tools need PaperTack Pro",
    "fr": "Certains outils nécessitent PaperTack Pro",
    "es": "Algunas herramientas requieren PaperTack Pro",
}

# name -> (captions, note). The order here is the order to upload in.
SCREENS = {
    "01-home": ({"en": "Your documents, one tap away",
                 "fr": "Vos documents, à portée de main",
                 "es": "Tus documentos, a un toque"}, None),
    "03-markup": ({"en": "Mark up with ink and highlighter",
                   "fr": "Annotez à l’encre et au surligneur",
                   "es": "Anota con tinta y marcador"}, None),
    "04-notebook": ({"en": "Take notes by hand",
                     "fr": "Prenez des notes à la main",
                     "es": "Toma notas a mano"}, None),
    "05-document-tools": ({"en": "Pages, PDF tools and export in one panel",
                           "fr": "Pages, outils PDF et export dans un seul panneau",
                           "es": "Páginas, herramientas PDF y exportación en un solo panel"}, SOME),
    "07-summary": ({"en": "Summaries that show their sources",
                    "fr": "Des résumés qui citent leurs pages",
                    "es": "Resúmenes que citan sus páginas"}, AI),
    "08-ask": ({"en": "Ask your documents, get the page",
                "fr": "Interrogez vos documents, obtenez la page",
                "es": "Pregunta a tus documentos y obtén la página"}, AI),
    "09-key-details": ({"en": "Receipts read for you",
                        "fr": "Vos reçus, lus pour vous",
                        "es": "Tus recibos, leídos por ti"}, AI),
    "11-find-redact": ({"en": "Find and black out names in one go",
                        "fr": "Trouvez et caviardez les noms en une fois",
                        "es": "Encuentra y censura nombres de una vez"}, PRO),
    "02-library": ({"en": "Every PDF and scan in one library",
                    "fr": "Tous vos PDF et numérisations dans une seule bibliothèque",
                    "es": "Todos tus PDF y escaneos en una sola biblioteca"}, None),
    "06-reading": ({"en": "Read in a clean, adjustable view",
                    "fr": "Lisez dans une vue épurée et réglable",
                    "es": "Lee en una vista limpia y ajustable"}, None),
    "10-translate": ({"en": "Translate a page, on your device",
                      "fr": "Traduisez une page, sur votre appareil",
                      "es": "Traduce una página, en tu dispositivo"}, None),
}

# canvas, shot width on the canvas, where the shot's top sits, headline size,
# screen corner radius and bezel (in screenshot pixels), and whether the whole
# screen is shown ("fit") or runs off the bottom ("bleed").
DEVICES = {
    "iphone-6.9": dict(size=(1320, 2868), shot_w=990, top=590, head=104, radius=150, bezel=24, mode="fit", island=True),
    "ipad-13": dict(size=(2064, 2752), shot_w=1740, top=560, head=120, radius=50, bezel=30, mode="bleed", island=False),
    "mac": dict(size=(2880, 1800), shot_w=2360, top=480, head=112, radius=12, bezel=0, mode="bleed", island=False),
}


def font(size, weight):
    f = ImageFont.truetype(str(FONT), size)
    f.set_variation_by_axes([weight])
    return f


def wrap(draw, text, f, width):
    """Fewest lines that fit, then the most even split for that count."""
    words = text.split()
    best = None
    def fits(lines):
        return all(draw.textlength(" ".join(l), font=f) <= width for l in lines)
    def splits(ws, n):
        if n == 1:
            yield [ws]
            return
        for i in range(1, len(ws) - n + 2):
            for rest in splits(ws[i:], n - 1):
                yield [ws[:i]] + rest
    for n in range(1, 4):
        options = [s for s in splits(words, n) if fits(s)]
        if options:
            best = min(options, key=lambda s: max(draw.textlength(" ".join(l), font=f) for l in s))
            break
    return [" ".join(l) for l in best] if best else None


def rounded(im, radius):
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, im.width - 1, im.height - 1], radius, fill=255)
    out = im.convert("RGBA")
    out.putalpha(mask)
    return out


def device_image(shot, d, scale):
    """The screenshot with rounded corners, inside a plain dark outline."""
    w = d["shot_w"]
    h = round(shot.height * scale)
    screen = shot.resize((w, h), Image.LANCZOS)
    if d["island"]:
        # the simulator's picture leaves out the Dynamic Island; draw a plain one
        g = ImageDraw.Draw(screen)
        iw, ih, iy = round(372 * scale), round(108 * scale), round(40 * scale)
        g.rounded_rectangle([(w - iw) // 2, iy, (w + iw) // 2, iy + ih], ih // 2, fill=(0, 0, 0))
    r = round(d["radius"] * scale)
    screen = rounded(screen, r)
    b = round(d["bezel"] * scale)
    if not b:
        frame = Image.new("RGBA", (w + 2, h + 2), (0, 0, 0, 0))
        ImageDraw.Draw(frame).rounded_rectangle([0, 0, w + 1, h + 1], r + 1, fill=(0, 0, 0, 46))
        frame.alpha_composite(screen, (1, 1))
        return frame
    frame = Image.new("RGBA", (w + 2 * b, h + 2 * b), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle([0, 0, frame.width - 1, frame.height - 1], r + b, fill=(22, 22, 28, 255))
    frame.alpha_composite(screen, (b, b))
    return frame


def compose(device, lang, name, hero):
    d = DEVICES[device]
    captions, note = SCREENS[name]
    src = SHOTS / device / lang / f"{name}.png"
    if not src.exists():
        return None
    W, H = d["size"]
    bg, fg = (VIOLET, WHITE) if hero else (LAVENDER, INK)
    canvas = Image.new("RGBA", (W, H), bg + (255,))
    draw = ImageDraw.Draw(canvas)

    # caption: as large as fits in two lines (three if it must), centred
    margin = round(W * 0.07)
    size = d["head"]
    note_f = font(round(d["head"] * 0.38), 600)
    note_h = round(d["head"] * 0.38 * 2.1) if note else 0
    while True:
        f = font(size, 750)
        lines = wrap(draw, captions[lang], f, W - 2 * margin)
        line_h = round(size * 1.16)
        gap = round(size * 0.42) if note else 0
        block = line_h * len(lines) + gap + note_h if lines else 0
        # two lines at most unless the words can't be made to fit, and the
        # whole caption clear of the device
        if lines and block <= d["top"] * 0.8 and (len(lines) <= 2 or size <= d["head"] * 0.8):
            break
        size -= 4
    y = max(round(d["top"] * 0.12), (d["top"] - block) // 2)
    for line in lines:
        draw.text((W / 2, y + line_h / 2), line, font=f, fill=fg, anchor="mm")
        y += line_h
    if note:
        text = note[lang]
        tw = draw.textlength(text, font=note_f)
        pad = round(note_h * 0.55)
        y += gap
        box = [W / 2 - tw / 2 - pad, y, W / 2 + tw / 2 + pad, y + note_h]
        draw.rounded_rectangle(box, note_h / 2, fill=WHITE if hero else VIOLET)
        draw.text((W / 2, y + note_h / 2), text, font=note_f, fill=VIOLET if hero else WHITE, anchor="mm")

    shot = Image.open(src).convert("RGB")
    scale = d["shot_w"] / shot.width
    dev = device_image(shot, d, scale)
    x = (W - dev.width) // 2
    top = d["top"]
    if d["mode"] == "fit":
        assert top + dev.height <= H - 40, (device, top + dev.height, H)

    # a soft shadow under the device
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    alpha = dev.getchannel("A").point(lambda a: a * (70 if hero else 46) // 255)
    shadow.paste((20, 12, 60, 255), (x, top + round(W * 0.014)), alpha)
    shadow = shadow.filter(ImageFilter.GaussianBlur(W * 0.02))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(dev, (x, top))

    out = OUT / device / lang / f"{name}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out, optimize=True)
    return out


def main():
    devices = sys.argv[1:] or list(DEVICES)
    for device in devices:
        for lang in ("en", "fr", "es"):
            for i, name in enumerate(SCREENS):
                out = compose(device, lang, name, hero=(i == 0))
                if out:
                    with Image.open(out) as im:
                        assert im.size == DEVICES[device]["size"] and im.mode == "RGB"
                    print(out.relative_to(ROOT))


if __name__ == "__main__":
    main()
