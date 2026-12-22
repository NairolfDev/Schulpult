"""Prüft spec/fixtures/looks.json: lesbarer Kontrast in jedem Modus, kein Lila. Aufruf: python tool/check_looks.py"""
import colorsys, json, pathlib, sys

data = json.loads((pathlib.Path(__file__).parent.parent / "spec/fixtures/looks.json").read_text(encoding="utf-8"))


def rgb(h): return [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]


def lum(h):
    r, g, b = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb(h)]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    a, b = sorted((lum(a), lum(b)), reverse=True)
    return (a + 0.05) / (b + 0.05)


def purple(h):
    hue, light, sat = colorsys.rgb_to_hls(*rgb(h))
    return 240 <= hue * 360 <= 325 and sat > 0.2 and 0.08 < light < 0.97


STATUS = ["cancelled", "substitution", "roomChange", "exam", "homework", "success", "accent", "text1", "text2"]
errors = []
for key, look in data["looks"].items():
    modes = {"light": look["light"], "dark": look["dark"], "amoled": {**look["dark"], **look["amoled"]}}
    for mode, c in modes.items():
        pairs = [(fg, bg) for fg in STATUS for bg in ("canvas", "surface", "nested")]
        pairs += [("onAccent", "accent"), ("onHeader", "header"), ("onNav", "nav"), ("onNavActive", "navActive"), ("onNow", "now")]
        if "note" in c: pairs += [("onNote", "note"), ("onRuler", "ruler"), ("onRuler", "rulerPast")]
        for fg, bg in pairs:
            if contrast(c[fg], c[bg]) < 4.5: errors.append(f"{key}/{mode}: {fg} auf {bg} nur {contrast(c[fg], c[bg]):.2f}")
        for i, (fill, on) in enumerate(look["subjects"]["light" if mode == "light" else "dark"]):
            if contrast(fill, on) < 4.5: errors.append(f"{key}/{mode}: Fach {i} Text nur {contrast(fill, on):.2f}")
            if key == "linie" and contrast(fill, c["canvas"]) < 2.9: errors.append(f"{key}/{mode}: Linie {i} auf Grund nur {contrast(fill, c['canvas']):.2f}")
            if purple(fill): errors.append(f"{key}/{mode}: Fach {i} {fill} ist lila")
        errors += [f"{key}/{mode}: {n} {v} ist lila" for n, v in c.items() if purple(v)]
assert purple("#7C3AED") and purple("#4F46E5") and not purple("#DB2777") and not purple("#2563EB")
print("\n".join(errors) or "Looks in Ordnung")
sys.exit(bool(errors))
