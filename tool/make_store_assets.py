"""Prepara le immagini per le schede degli store in store/:
- android/<lingua>/: schermate del telefono (1080×1920) per Google Play, con una didascalia sopra
- ios/<lingua>/: schermate per l'App Store (iPhone 6,9"/6,7", 1290×2796, senza trasparenza), idem
- icon-512.png e feature-graphic-<lingua>.png (1024×500) per Google Play.

Prima rigenera le schermate:
  flutter test tool/screenshots/screenshots_test.dart --update-goldens
  SHOTS=ios flutter test tool/screenshots/screenshots_test.dart --update-goldens
poi: python3 tool/make_store_assets.py"""
import pathlib
import shutil

from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
SHOTS = ROOT / "tool" / "screenshots"
OUT = ROOT / "store"
FONT = str(ROOT / "assets" / "fonts" / "PatrickHand-Regular.ttf")

TERRACOTTA = (180, 83, 42)
TERRACOTTA_2 = (190, 98, 58)
CREAM = (254, 246, 232)
INK = (59, 42, 30)

# In ordine di presentazione (al massimo 8 per Google Play), con le didascalie.
PICK = [
    ("01_mine", "Your family recipe book", "Il ricettario di famiglia"),
    ("02_recipe", "Every recipe, like on paper", "Ogni ricetta, come sul quaderno"),
    ("20_events", "Menus for every occasion", "Un menù per ogni occasione"),
    ("22_event_dishes", "Who cooks what, all sorted", "Chi prepara cosa, tutto chiaro"),
    ("24_shopping", "The shopping list writes itself", "La spesa si scrive da sola"),
    ("23_plan", "Plan your week's meals", "Organizza i pasti della settimana"),
    ("05_groups", "Share with the whole family", "Condividi con tutta la famiglia"),
    ("10_dark", "Your colours, light or dark", "I tuoi colori, chiaro o scuro"),
]


def tablecloth(size):
    w, h = size
    g = Image.new("RGB", size, TERRACOTTA)
    d = ImageDraw.Draw(g)
    step = max(40, w // 27)
    for x in range(0, w, step):
        d.rectangle([x, 0, x + step // 2 - 1, h], fill=TERRACOTTA_2)
    for y in range(0, h, step):
        d.rectangle([0, y, w, y + step // 2 - 1], fill=TERRACOTTA_2)
    return g


def framed(shot: Image.Image, caption: str) -> Image.Image:
    """Schermata rimpicciolita su tovaglia, con la didascalia scritta a mano sopra (stessa misura)."""
    w, h = shot.size
    out = tablecloth((w, h))
    d = ImageDraw.Draw(out)
    top = int(h * 0.135)
    # Didascalia su un cartoncino color crema.
    size = int(w * 0.085)
    font = ImageFont.truetype(FONT, size)
    while d.textlength(caption, font=font) > w * 0.86 and size > 20:
        size -= 2
        font = ImageFont.truetype(FONT, size)
    tw = d.textlength(caption, font=font)
    pad = int(w * 0.04)
    box = [(w - tw) / 2 - pad, top * 0.22, (w + tw) / 2 + pad, top * 0.22 + size * 1.5]
    d.rounded_rectangle(box, radius=int(w * 0.03), fill=CREAM)
    d.text((w / 2, (box[1] + box[3]) / 2), caption, font=font, fill=TERRACOTTA, anchor="mm")
    # Schermata con angoli arrotondati.
    scale = (h - top - h * 0.03) / h
    sw, sh = int(w * scale), int(h * scale)
    s = shot.resize((sw, sh), Image.LANCZOS)
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw, sh], radius=int(sw * 0.05), fill=255)
    x = (w - sw) // 2
    shadow = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([0, 0, sw, sh], radius=int(sw * 0.05), fill=90)
    out.paste((40, 20, 10), (x + 8, top + 10), shadow)
    out.paste(s, (x, top), mask)
    return out


# Solo le immagini: i testi in store/testi/ restano.
for sub in ("android", "ios", "banner"):
    shutil.rmtree(OUT / sub, ignore_errors=True)
for store, src in (("android", "out"), ("ios", "out_ios")):
    for lang in ("en", "it"):
        d = OUT / store / lang
        d.mkdir(parents=True)
        for i, (name, en, it) in enumerate(PICK, 1):
            im = Image.open(SHOTS / src / lang / f"{name}.png").convert("RGB")
            framed(im, en if lang == "en" else it).save(d / f"{i:02d}_{name[3:]}.png", optimize=True)

# App Store: anche le misure dei 6,3" (1206×2622) e 6,1" (1179×2556), richieste se manca la sezione 6,9".
for lang in ("en", "it"):
    for size in ((1206, 2622), (1179, 2556)):
        d = OUT / "ios" / f"{lang}-{size[0]}x{size[1]}"
        d.mkdir(parents=True)
        for f in sorted((OUT / "ios" / lang).glob("*.png")):
            Image.open(f).convert("RGB").resize(size, Image.LANCZOS).save(d / f.name, optimize=True)

icon = Image.open(ROOT / "assets" / "icon.png").convert("RGBA").resize((512, 512), Image.LANCZOS)
bg = Image.new("RGB", (512, 512), CREAM)  # Google Play: PNG 32 bit va bene, ma niente trasparenza è più sicuro
bg.paste(icon, (0, 0), icon)
bg.save(OUT / "icon-512.png")

# Copertina Google Play (1024×500): tovaglia, logo e motto a mano, in ogni lingua.
MOTTO = {
    "en": ("Family recipes, event menus", "and the shopping list, together"),
    "it": ("Ricette di famiglia, menù", "e lista della spesa, insieme"),
}
for lang, (l1, l2) in MOTTO.items():
    W, H = 1024, 500
    g = tablecloth((W, H))
    d = ImageDraw.Draw(g)
    d.rounded_rectangle([40, 40, W - 40, H - 40], radius=28, fill=CREAM)
    logo = Image.open(ROOT / "assets" / "logo.png").convert("RGBA").resize((340, 340), Image.LANCZOS)
    g.paste(logo, (70, 80), logo)
    hand = ImageFont.truetype(FONT, 92)
    body = ImageFont.truetype(FONT, 44)
    d.text((440, 140), "FamilyRecipes", font=hand, fill=TERRACOTTA)
    d.text((444, 260), l1, font=body, fill=INK)
    d.text((444, 312), l2, font=body, fill=INK)
    g.save(OUT / f"feature-graphic-{lang}.png")

# Banner orizzontali per l'App Store (5244×2950, 3840×2560, 1920×1280): logo, nome, motto e tre schermate.
BANNER_SHOTS = ["01_mine", "22_event_dishes", "24_shopping"]


def banner(W, H, lang, l1, l2):
    g = tablecloth((W, H))
    d = ImageDraw.Draw(g)
    u = H / 1280  # unità: tutto in proporzione all'altezza
    m = int(60 * u)
    card_w = int(W * 0.37)
    d.rounded_rectangle([m, m, card_w, H - m], radius=int(48 * u), fill=CREAM)
    logo_s = int(min(card_w - 2 * m, H * 0.42))
    logo = Image.open(ROOT / "assets" / "logo.png").convert("RGBA").resize((logo_s, logo_s), Image.LANCZOS)
    cx = (m + card_w) // 2
    g.paste(logo, (cx - logo_s // 2, int(H * 0.09)), logo)
    size = int(150 * u)
    hand = ImageFont.truetype(FONT, size)
    while d.textlength("FamilyRecipes", font=hand) > card_w - 3 * m:
        size -= 4
        hand = ImageFont.truetype(FONT, size)
    d.text((cx, int(H * 0.62)), "FamilyRecipes", font=hand, fill=TERRACOTTA, anchor="mm")
    bsize = int(72 * u)
    body = ImageFont.truetype(FONT, bsize)
    while max(d.textlength(l1, font=body), d.textlength(l2, font=body)) > card_w - 3 * m:
        bsize -= 2
        body = ImageFont.truetype(FONT, bsize)
    d.text((cx, int(H * 0.75)), l1, font=body, fill=INK, anchor="mm")
    d.text((cx, int(H * 0.75) + int(bsize * 1.25)), l2, font=body, fill=INK, anchor="mm")
    # Tre telefoni a destra, quello centrale un po' più in alto.
    area_x0, area_x1 = card_w + m, W - m
    gap = int(36 * u)
    # Telefoni grandi quanto ci stanno: in altezza (84%) o in larghezza (tre più gli spazi).
    pw = min(int(H * 0.84 * 1290 / 2796), (area_x1 - area_x0 - 2 * gap) // 3)
    ph = int(pw * 2796 / 1290)
    total = 3 * pw + 2 * gap
    x = area_x0 + (area_x1 - area_x0 - total) // 2
    for i, name in enumerate(BANNER_SHOTS):
        shot = Image.open(SHOTS / "out_ios" / lang / f"{name}.png").convert("RGB").resize((pw, ph), Image.LANCZOS)
        mask = Image.new("L", (pw, ph), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, pw, ph], radius=int(pw * 0.08), fill=255)
        y = (H - ph) // 2 + (-int(30 * u) if i == 1 else int(30 * u))
        shadow = Image.new("L", (pw, ph), 0)
        ImageDraw.Draw(shadow).rounded_rectangle([0, 0, pw, ph], radius=int(pw * 0.08), fill=110)
        g.paste((40, 20, 10), (x + int(14 * u), y + int(18 * u)), shadow)
        g.paste(shot, (x, y), mask)
        x += pw + gap
    return g


(OUT / "banner").mkdir(exist_ok=True)
for lang, (l1, l2) in MOTTO.items():
    for W, H in ((5244, 2950), (3840, 2560), (1920, 1280)):
        banner(W, H, lang, l1, l2).save(OUT / "banner" / f"{lang}-{W}x{H}.png", optimize=True)
print("Immagini pronte in", OUT)
