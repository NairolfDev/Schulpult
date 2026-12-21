"""Baut die Schriften der drei Looks nach assets/fonts: feste Schnitte, nur lateinische Zeichen.

Aufruf: python -I tool/build_fonts.py <Ordner mit den Originalen>   (braucht fontTools)
Originale: github.com/google/fonts, ofl/{overpass,playpensans,atkinsonhyperlegible,archivo}
"""
import pathlib, shutil, sys
from concurrent.futures import ProcessPoolExecutor

from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

OUT = pathlib.Path(__file__).resolve().parent.parent / "assets/fonts"
# Datei, Original, Familie, Schnitt, Stärke, Achsen
CUTS = [
    ("overpass_regular", "Overpass", "Overpass", "Regular", 400, {"wght": 400}),
    ("overpass_semibold", "Overpass", "Overpass", "SemiBold", 600, {"wght": 600}),
    ("overpass_extrabold", "Overpass", "Overpass", "ExtraBold", 800, {"wght": 800}),
    ("overpass_black", "Overpass", "Overpass", "Black", 900, {"wght": 900}),
    ("playpen_bold", "PlaypenSans", "Playpen Sans", "Bold", 700, {"wght": 700}),
    ("atkinson_regular", "Atkinson-Regular", "Atkinson Hyperlegible", "Regular", 400, {}),
    ("atkinson_bold", "Atkinson-Bold", "Atkinson Hyperlegible", "Bold", 700, {}),
    ("archivo_regular", "Archivo", "Archivo", "Regular", 400, {"wght": 400, "wdth": 100}),
    ("archivo_semibold", "Archivo", "Archivo", "SemiBold", 600, {"wght": 600, "wdth": 100}),
    ("archivo_extrabold", "Archivo", "Archivo", "ExtraBold", 800, {"wght": 800, "wdth": 100}),
    ("archivo_wide_black", "Archivo", "Archivo Expanded", "Black", 900, {"wght": 900, "wdth": 125}),
]
# Latein mit Erweiterung A (Namen aus ganz Europa), Rumänisch, Satzzeichen, Pfeile, Rechenzeichen
CHARS = [*range(0x20, 0x7F), *range(0xA0, 0x180), *range(0x218, 0x21C), 0x1E9E, *range(0x2010, 0x2028), 0x2030, 0x2032, 0x2033,
         0x2039, 0x203A, 0x2044, 0x20AC, 0x2122, *range(0x2190, 0x2194), 0x2212, 0x2248, 0x2260, 0x2264, 0x2265]
# Was einer Schrift fehlt (İ in Atkinson), zeichnet das System mit seiner eigenen.
MUST = "ABCXYZabcxyz0123456789ÄÖÜäöüßŠšČčĆćŽžĐđŁłŞşĞğıŐőŰű€–…„“"


def build(cut, src):
    file, source, family, style, weight, axes = cut
    font = TTFont(src / f"{source}.ttf")
    options = Options()
    options.layout_features = ["kern", "mark", "mkmk", "ccmp", "locl", "liga", "tnum", "lnum"]
    options.hinting = False
    options.drop_tables += ["meta"]
    options.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    subsetter = Subsetter(options)
    subsetter.populate(unicodes=CHARS)
    subsetter.subset(font)
    if axes:
        font = instantiateVariableFont(font, axes)
    ps = f"{family.replace(' ', '')}-{style}"
    name = font["name"]
    for i in (16, 17, 25): name.removeNames(nameID=i)
    for i, text in {1: family if style in ("Regular", "Bold") else f"{family} {style}", 2: style if style in ("Regular", "Bold") else "Regular", 3: f"{ps};Schulpult", 4: f"{family} {style}", 6: ps}.items():
        name.removeNames(nameID=i)
        name.setName(text, i, 3, 1, 0x409)
    if style not in ("Regular", "Bold"):
        name.setName(family, 16, 3, 1, 0x409)
        name.setName(style, 17, 3, 1, 0x409)
    font["OS/2"].usWeightClass = weight
    missing = [c for c in MUST if ord(c) not in font.getBestCmap()]
    assert not missing, f"{file}: fehlt {missing}"
    assert "fvar" not in font
    font.save(OUT / f"{file}.ttf")
    font.flavor = "woff"
    font.save(OUT / f"{file}.woff")
    feats = {f.FeatureTag for f in font["GSUB"].table.FeatureList.FeatureRecord} if "GSUB" in font else set()
    return f"{file:20} {ps:28} ttf {(OUT / f'{file}.ttf').stat().st_size // 1024:3} KB  woff {(OUT / f'{file}.woff').stat().st_size // 1024:3} KB  {'tnum' if 'tnum' in feats else 'ohne tnum'}"


if __name__ == "__main__":
    src = pathlib.Path(sys.argv[1])
    OUT.mkdir(parents=True, exist_ok=True)
    for f in src.glob("OFL-*.txt"): shutil.copy(f, OUT / f.name)
    with ProcessPoolExecutor() as pool:
        for line in pool.map(build, CUTS, [src] * len(CUTS)): print(line)
