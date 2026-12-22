package dev.nairolf.schulpult.nativepreview.wear

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance

/** Die drei Looks aus docs/native/DESIGN.md. Werte 1:1 aus spec/fixtures/looks.json, LooksTest prüft jeden davon. */
enum class Look(
    val key: String, val de: String, val en: String, val claimDe: String, val claimEn: String,
    /** Radien in dp. */
    val card: Int, val control: Int, val tile: Int,
) {
    LINIE("linie", "Linienplan", "Transit line", "Dein Tag als Linie mit Stationen", "Your day as a line with stops", 6, 6, 0),
    HEFT("heft", "Schulheft", "Exercise book", "Kariertes Papier und bunte Hefteinbände", "Squared paper and coloured covers", 6, 8, 6),
    BLOCK("block", "Farbblöcke", "Colour blocks", "Die aktuelle Stunde füllt den Bildschirm", "The current lesson fills the screen", 0, 14, 0);

    companion object { fun of(key: String?): Look = entries.firstOrNull { it.key == key } ?: LINIE }
}

/** Farbrollen eines Looks. Die Rollen nach `success` hat nur das Heft. */
@Immutable
internal data class SpColors(
    val look: Look, val dark: Boolean,
    val canvas: Color, val surface: Color, val nested: Color, val border: Color,
    val text1: Color, val text2: Color, val accent: Color, val onAccent: Color,
    val header: Color, val onHeader: Color, val nav: Color, val onNav: Color, val navActive: Color, val onNavActive: Color,
    val now: Color, val onNow: Color, val past: Color,
    val cancelled: Color, val substitution: Color, val roomChange: Color, val exam: Color, val homework: Color, val success: Color,
    val gridLine: Color = Color.Unspecified, val margin: Color = Color.Unspecified,
    val note: Color = Color.Unspecified, val onNote: Color = Color.Unspecified,
    val ruler: Color = Color.Unspecified, val rulerPast: Color = Color.Unspecified, val onRuler: Color = Color.Unspecified,
) {
    /** Die dritte, blasse Textfarbe gibt es nicht mehr. */
    val text3: Color get() = text2
    /** Zusatzstunde: kein eigener Ton, das Wort steht immer dabei. */
    val special: Color get() = success
}

internal fun lookTokens(look: Look, dark: Boolean, amoled: Boolean): SpColors {
    val base = tokens.getValue(look)
    if (!dark) return base.first
    return if (amoled) amoledOver(base.second) else base.second
}

private val tokens: Map<Look, Pair<SpColors, SpColors>> = mapOf(
    Look.LINIE to Pair(
        SpColors(
            Look.LINIE, false,
            canvas = Color(0xFFFFFFFF), surface = Color(0xFFF3F5F7), nested = Color(0xFFE6EAEE), border = Color(0xFFD3D9DF),
            text1 = Color(0xFF0F1419), text2 = Color(0xFF46515C), accent = Color(0xFF0A4FD6), onAccent = Color(0xFFFFFFFF),
            header = Color(0xFFFFD000), onHeader = Color(0xFF0F1419), nav = Color(0xFF0F1419), onNav = Color(0xFFD4DAE0),
            navActive = Color(0xFFFFD000), onNavActive = Color(0xFF0F1419), now = Color(0xFFFFD000), onNow = Color(0xFF0F1419),
            past = Color(0xFFAAB3BC), cancelled = Color(0xFFB3140D), substitution = Color(0xFFA84300), roomChange = Color(0xFF8A5A00),
            exam = Color(0xFFB3155F), homework = Color(0xFF0369A1), success = Color(0xFF0B7A36),
        ),
        SpColors(
            Look.LINIE, true,
            canvas = Color(0xFF12171C), surface = Color(0xFF1C232A), nested = Color(0xFF28313A), border = Color(0xFF38434E),
            text1 = Color(0xFFF4F6F8), text2 = Color(0xFFB3BEC8), accent = Color(0xFF7FB2FF), onAccent = Color(0xFF0B1420),
            header = Color(0xFFFFD000), onHeader = Color(0xFF0F1419), nav = Color(0xFF1C232A), onNav = Color(0xFFC3CCD4),
            navActive = Color(0xFFFFD000), onNavActive = Color(0xFF0F1419), now = Color(0xFFFFD000), onNow = Color(0xFF0F1419),
            past = Color(0xFF56626D), cancelled = Color(0xFFFF8A80), substitution = Color(0xFFFFA45C), roomChange = Color(0xFFFFD166),
            exam = Color(0xFFFF8FB8), homework = Color(0xFF6CC7F5), success = Color(0xFF6FD98F),
        ),
    ),
    Look.HEFT to Pair(
        SpColors(
            Look.HEFT, false,
            canvas = Color(0xFFFCFDFD), gridLine = Color(0xFFD3E4F0), margin = Color(0xFFE4888A), surface = Color(0xFFFFFFFF),
            nested = Color(0xFFE8F0F7), border = Color(0xFF9FB7CC), text1 = Color(0xFF14233A), text2 = Color(0xFF41526B),
            accent = Color(0xFF1F66AD), onAccent = Color(0xFFFFFFFF), header = Color(0xFFFCFDFD), onHeader = Color(0xFF14233A),
            nav = Color(0xFF24456E), onNav = Color(0xFFDBE7F3), navActive = Color(0xFFFCFDFD), onNavActive = Color(0xFF14233A),
            now = Color(0xFF1F66AD), onNow = Color(0xFFFFFFFF), note = Color(0xFFFFE98A), onNote = Color(0xFF14233A),
            ruler = Color(0xFFF6CF5A), rulerPast = Color(0xFFE3AB1C), onRuler = Color(0xFF3B2A05), past = Color(0xFF5F7084),
            cancelled = Color(0xFFA3201A), substitution = Color(0xFFA34100), roomChange = Color(0xFF805300), exam = Color(0xFFA81C5A),
            homework = Color(0xFF0B5F8F), success = Color(0xFF2F6B1A),
        ),
        SpColors(
            Look.HEFT, true,
            canvas = Color(0xFF16243A), gridLine = Color(0xFF22344F), margin = Color(0xFF8C4650), surface = Color(0xFF1E3050),
            nested = Color(0xFF294064), border = Color(0xFF45608A), text1 = Color(0xFFF3F6FA), text2 = Color(0xFFB9C8DC),
            accent = Color(0xFF8FC1F2), onAccent = Color(0xFF0E1B2E), header = Color(0xFF16243A), onHeader = Color(0xFFF3F6FA),
            nav = Color(0xFF0E1B2E), onNav = Color(0xFFB9C8DC), navActive = Color(0xFFF3F6FA), onNavActive = Color(0xFF14233A),
            now = Color(0xFF2A74BF), onNow = Color(0xFFFFFFFF), note = Color(0xFFF2D869), onNote = Color(0xFF14233A),
            ruler = Color(0xFFF0C74C), rulerPast = Color(0xFFD49C16), onRuler = Color(0xFF3B2A05), past = Color(0xFF52647F),
            cancelled = Color(0xFFFF9A92), substitution = Color(0xFFFFAE73), roomChange = Color(0xFFFFD37A), exam = Color(0xFFFF9DC0),
            homework = Color(0xFF8FD0F5), success = Color(0xFF9BD982),
        ),
    ),
    Look.BLOCK to Pair(
        SpColors(
            Look.BLOCK, false,
            canvas = Color(0xFFFFFFFF), surface = Color(0xFFF1F3F2), nested = Color(0xFFE2E6E4), border = Color(0xFFCDD3D0),
            text1 = Color(0xFF101312), text2 = Color(0xFF4A524F), accent = Color(0xFF1A55E3), onAccent = Color(0xFFFFFFFF),
            header = Color(0xFFFFFFFF), onHeader = Color(0xFF101312), nav = Color(0xFF101312), onNav = Color(0xFFC3CAC7),
            navActive = Color(0xFFFFFFFF), onNavActive = Color(0xFF101312), now = Color(0xFFFF6B3D), onNow = Color(0xFF2A0C02),
            past = Color(0xFFD5DAD8), cancelled = Color(0xFFB3190F), substitution = Color(0xFFA84300), roomChange = Color(0xFF855600),
            exam = Color(0xFFB3155F), homework = Color(0xFF05659A), success = Color(0xFF17743A),
        ),
        SpColors(
            Look.BLOCK, true,
            canvas = Color(0xFF101312), surface = Color(0xFF1B1F1E), nested = Color(0xFF2A302E), border = Color(0xFF3C4441),
            text1 = Color(0xFFFFFFFF), text2 = Color(0xFFC3CAC7), accent = Color(0xFF8AB0FF), onAccent = Color(0xFF0B1430),
            header = Color(0xFF101312), onHeader = Color(0xFFFFFFFF), nav = Color(0xFF101312), onNav = Color(0xFFC3CAC7),
            navActive = Color(0xFFFFFFFF), onNavActive = Color(0xFF101312), now = Color(0xFFFF6B3D), onNow = Color(0xFF2A0C02),
            past = Color(0xFF2A302E), cancelled = Color(0xFFFF9A8A), substitution = Color(0xFFFFAE73), roomChange = Color(0xFFFFD23F),
            exam = Color(0xFFFF8FAE), homework = Color(0xFF5CC8FF), success = Color(0xFF7FDD9A),
        ),
    ),
)

private fun amoledOver(c: SpColors): SpColors = when (c.look) {
    Look.LINIE -> c.copy(canvas = Color(0xFF000000), surface = Color(0xFF0E1216), nested = Color(0xFF1A2026), border = Color(0xFF2B343D),
        nav = Color(0xFF0E1216))
    Look.HEFT -> c.copy(canvas = Color(0xFF000000), gridLine = Color(0xFF101A29), margin = Color(0xFF5A2C33), surface = Color(0xFF0D1624),
        nested = Color(0xFF182539), border = Color(0xFF30435F), header = Color(0xFF000000), nav = Color(0xFF070D17))
    Look.BLOCK -> c.copy(canvas = Color(0xFF000000), surface = Color(0xFF101312), nested = Color(0xFF1D2220), border = Color(0xFF303735),
        header = Color(0xFF000000), nav = Color(0xFF000000))
}

private fun pairs(vararg argb: Long): List<Pair<Color, Color>> = argb.toList().chunked(2).map { (fill, on) -> Color(fill) to Color(on) }

/** Fachfarben je Look: Füllung und Text darauf, hell und dunkel. */
private val subjects: Map<Look, Pair<List<Pair<Color, Color>>, List<Pair<Color, Color>>>> = mapOf(
    Look.LINIE to Pair(
        pairs(0xFFE2231A, 0xFFFFFFFF, 0xFF0A4FD6, 0xFFFFFFFF, 0xFF00803F, 0xFFFFFFFF, 0xFFEE6A00, 0xFF0F1419, 0xFF0A74B3, 0xFFFFFFFF, 0xFFCF2468, 0xFFFFFFFF, 0xFF007F6C, 0xFFFFFFFF, 0xFF8A5A2B, 0xFFFFFFFF, 0xFF5B6670, 0xFFFFFFFF),
        pairs(0xFFFF6B62, 0xFF0F1419, 0xFF6FA3FF, 0xFF0F1419, 0xFF4CCB85, 0xFF0F1419, 0xFFFF9A45, 0xFF0F1419, 0xFF58BDF2, 0xFF0F1419, 0xFFFF7FAE, 0xFF0F1419, 0xFF3FD0BB, 0xFF0F1419, 0xFFD3A06C, 0xFF0F1419, 0xFFA9B5C0, 0xFF0F1419),
    ),
    Look.HEFT to Pair(
        pairs(0xFFC8322B, 0xFFFFFFFF, 0xFF24456E, 0xFFFFFFFF, 0xFFF2B90F, 0xFF14233A, 0xFF0B7F74, 0xFFFFFFFF, 0xFF7A4A21, 0xFFFFFFFF, 0xFF3C7D22, 0xFFFFFFFF, 0xFF1F66AD, 0xFFFFFFFF, 0xFFB54C06, 0xFFFFFFFF, 0xFFA3264F, 0xFFFFFFFF),
        pairs(0xFFC8322B, 0xFFFFFFFF, 0xFF3A639A, 0xFFFFFFFF, 0xFFF2B90F, 0xFF14233A, 0xFF0B7F74, 0xFFFFFFFF, 0xFF8A5629, 0xFFFFFFFF, 0xFF3C7D22, 0xFFFFFFFF, 0xFF2A74BF, 0xFFFFFFFF, 0xFFB54C06, 0xFFFFFFFF, 0xFFB02F59, 0xFFFFFFFF),
    ),
    Look.BLOCK to Pair(
        pairs(0xFFFF6B3D, 0xFF2A0C02, 0xFF19C2A5, 0xFF06231E, 0xFFFFD23F, 0xFF2A2000, 0xFF1F5CF0, 0xFFFFFFFF, 0xFFFF8FAE, 0xFF33050F, 0xFF5CC8FF, 0xFF04202E, 0xFFB7E34A, 0xFF1C2603, 0xFFD8D1C0, 0xFF1F1C14, 0xFFE5484D, 0xFF2A0204),
        pairs(0xFFFF6B3D, 0xFF2A0C02, 0xFF19C2A5, 0xFF06231E, 0xFFFFD23F, 0xFF2A2000, 0xFF1F5CF0, 0xFFFFFFFF, 0xFFFF8FAE, 0xFF33050F, 0xFF5CC8FF, 0xFF04202E, 0xFFB7E34A, 0xFF1C2603, 0xFFE9E4D8, 0xFF1F1C14, 0xFFE5484D, 0xFF2A0204),
    ),
)

/** Schwarz oder Weiß, je nachdem, was auf [fill] besser lesbar ist. */
internal fun readableOn(fill: Color): Color = if (fill.luminance() > 0.179f) Color.Black else Color.White

/** Farbton 240° bis 325° mit sichtbarer Sättigung, wie purple() in tool/check_looks.py. */
internal fun isPurple(argb: Int): Boolean {
    val r = (argb shr 16 and 255) / 255f; val g = (argb shr 8 and 255) / 255f; val b = (argb and 255) / 255f
    val max = maxOf(r, g, b); val min = minOf(r, g, b); val d = max - min
    if (d == 0f) return false
    val light = (max + min) / 2
    val sat = if (light <= 0.5f) d / (max + min) else d / (2 - max - min)
    val hue = 60 * when (max) { r -> ((g - b) / d + 6) % 6; g -> (b - r) / d + 2; else -> (r - g) / d + 4 }
    return hue in 240f..325f && sat > 0.2f && light > 0.08f && light < 0.97f
}

/** Füllung und Text darauf. [custom] (0xRRGGBB oder ARGB, immer deckend) hat Vorrang, außer es wäre lila. */
internal fun subjectPair(look: Look, dark: Boolean, subject: String, custom: Int?): Pair<Color, Color> {
    if (custom != null && !isPurple(custom)) return Color(custom or (0xFF shl 24)).let { it to readableOn(it) }
    return subjects.getValue(look).let { if (dark) it.second else it.first }[subjectHueIndex(subject)]
}

/** Platz des Fachs in der Palette, FNV-1a wie auf dem Handy; ohne Namen das neutrale Braun an Stelle 7. */
internal fun subjectHueIndex(subject: String): Int {
    val key = subject.trim().uppercase(java.util.Locale.ROOT)
    if (key.isEmpty()) return 7
    var hash = 0x811C9DC5L
    for (ch in key) { hash = hash xor ch.code.toLong(); hash = (hash * 0x01000193L) and 0xFFFFFFFFL }
    return (hash % 9).toInt()
}

/** Die Uhr ist immer dunkel, auf schwarzem Grund. */
internal fun watchColors(look: Look): SpColors = lookTokens(look, dark = true, amoled = true)

/** Farben einer Stunde: ihre eigene Farbe, falls das Handy eine mitschickt, sonst die Fachfarbe des Looks. */
internal fun lessonPair(look: Look, lesson: WearLesson): Pair<Color, Color> = subjectPair(look, true, lesson.subject.ifEmpty { lesson.label }, lesson.color)

/** Fläche der laufenden oder nächsten Stunde: im Linienplan die Rolle `now`, sonst die Fachfarbe. */
internal fun nowPair(c: SpColors, lesson: WearLesson?): Pair<Color, Color> =
    if (c.look == Look.LINIE || lesson == null) c.now to c.onNow else lessonPair(c.look, lesson)

/** Vergangener Anteil im Farbblock: so weit abgedunkelt, wie der Text darauf lesbar bleibt. */
internal fun elapsedShade(fill: Color, on: Color): Color =
    listOf(0.10f, 0.07f, 0.04f, 0.02f).map { darker(fill, it) }.firstOrNull { contrast(it, on) >= 4.5f } ?: fill

internal fun contrast(a: Color, b: Color): Float {
    val x = a.luminance(); val y = b.luminance()
    return (maxOf(x, y) + 0.05f) / (minOf(x, y) + 0.05f)
}

/** Dunklerer Ton einer Einbandfarbe für Rücken und Kante. */
internal fun darker(fill: Color, by: Float) = lerp(fill, Color.Black, by)
