package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

internal enum class SchoolSection { HOME, TIMETABLE, COURSES, PLANNER, GRADES, ABSENCES, MESSAGES, SEARCH, OFFICE, SERVICES, SETTINGS, MORE }

/** Ziele, die auf dem Handy unter „Mehr“ liegen. */
internal val moreSections = setOf(SchoolSection.MORE, SchoolSection.COURSES, SchoolSection.ABSENCES, SchoolSection.MESSAGES, SchoolSection.SEARCH, SchoolSection.OFFICE, SchoolSection.SERVICES, SchoolSection.SETTINGS)

private class NavItem(val section: SchoolSection, val de: String, val en: String, val icon: ImageVector)

private val phoneItems = listOf(
    NavItem(SchoolSection.HOME, "Start", "Home", Ico.home), NavItem(SchoolSection.TIMETABLE, "Plan", "Plan", Ico.plan),
    NavItem(SchoolSection.PLANNER, "Aufgaben", "Tasks", Ico.tasks), NavItem(SchoolSection.GRADES, "Noten", "Grades", Ico.grades),
    NavItem(SchoolSection.MORE, "Mehr", "More", Ico.more),
)
private val sideItems = listOf(
    NavItem(SchoolSection.HOME, "Start", "Home", Ico.home), NavItem(SchoolSection.TIMETABLE, "Plan", "Plan", Ico.plan),
    NavItem(SchoolSection.GRADES, "Noten", "Grades", Ico.grades), NavItem(SchoolSection.ABSENCES, "Fehlzeiten", "Absences", Ico.absences),
    NavItem(SchoolSection.SEARCH, "Suche & Räume", "Search & rooms", Ico.rooms), NavItem(SchoolSection.PLANNER, "Planer", "Planner", Ico.tasks),
    NavItem(SchoolSection.COURSES, "Eduvidual", "Eduvidual", Ico.edu), NavItem(SchoolSection.MESSAGES, "Nachrichten", "Messages", Ico.messages),
    NavItem(SchoolSection.OFFICE, "Sprechstunden", "Office hours", Ico.schedule), NavItem(SchoolSection.SERVICES, "Dienste", "Services", Ico.group),
)

@Composable
private fun NavIcon(icon: ImageVector, label: String?, badge: Int, tint: Color = LocalContentColor.current) {
    if (badge > 0) BadgedBox(badge = {
        Badge(
            containerColor = sp.cancelled,
            contentColor = readableOn(sp.cancelled),
        ) {
            Text(if (badge > 9) "9+" else badge.toString(), fontWeight = FontWeight.Bold, fontSize = 13.sp)
        }
    }) { Icon(icon, label, tint = tint) }
    else Icon(icon, label, tint = tint)
}

/** Rahmen der App: Handy mit unterer Leiste, breit mit linker Seitenleiste. */
@Composable
internal fun AppShell(wide: Boolean, section: SchoolSection, text: Copy, unread: Int, initials: String, hidden: Set<SchoolSection>, onSection: (SchoolSection) -> Unit, content: @Composable () -> Unit) {
    // Der Plan zeichnet sein Raster selbst; der rote Rand des Papiers liefe dort durch die Uhrzeiten.
    val margin = section != SchoolSection.TIMETABLE
    if (wide) {
        SystemBars(navigation = sp.canvas)
        Row(Modifier.fillMaxSize().background(sp.canvas)) {
            Column(Modifier.width(248.dp).fillMaxHeight().background(sp.nav).statusBarsPadding().navigationBarsPadding().padding(12.dp)) {
                Row(Modifier.padding(start = 6.dp, top = 6.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    SchulpultLogo(36.dp)
                    Text("Schulpult", style = MaterialTheme.typography.titleLarge, color = sp.onNav)
                }
                Row(Modifier.fillMaxWidth().clip(sp.controlShape).border(1.dp, sp.onNav, sp.controlShape).clickable { onSection(SchoolSection.SEARCH) }.heightIn(min = 48.dp).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Ico.search, null, Modifier.size(20.dp), tint = sp.onNav)
                    Text(text("Suche", "Search"), Modifier.padding(start = 10.dp).weight(1f), color = sp.onNav, style = MaterialTheme.typography.bodyMedium)
                    Text(text("Strg K", "Ctrl K"), color = sp.onNav, style = MaterialTheme.typography.labelSmall)
                }
                Spacer(Modifier.height(12.dp))
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    sideItems.filter { it.section !in hidden }.forEach { item ->
                        val selected = item.section == section
                        val fg = if (selected) sp.onNavActive else sp.onNav
                        Row(
                            Modifier.fillMaxWidth().clip(sp.controlShape).background(if (selected) sp.navActive else Color.Transparent)
                                .selectable(selected, role = Role.Tab) { onSection(item.section) }.heightIn(min = 48.dp).padding(horizontal = 16.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp),
                        ) {
                            NavIcon(item.icon, text(item.de, item.en), if (item.section == SchoolSection.MESSAGES) unread else 0, tint = fg)
                            Text(text(item.de, item.en), color = fg, fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    val settings = section == SchoolSection.SETTINGS
                    IconButton({ onSection(SchoolSection.SETTINGS) }, Modifier.background(if (settings) sp.navActive else Color.Transparent, sp.controlShape)) { Icon(Ico.settings, text("Einstellungen", "Settings"), tint = if (settings) sp.onNavActive else sp.onNav) }
                    Box(Modifier.size(48.dp).clip(CircleShape).clickable(onClickLabel = text("Profil", "Profile")) { onSection(SchoolSection.SETTINGS) }, contentAlignment = Alignment.Center) { Avatar(initials, 40.dp, fill = sp.onNav, on = sp.nav) }
                }
            }
            Box(Modifier.weight(1f).fillMaxHeight().paper(margin).navigationBarsPadding()) { content() }
        }
    } else {
        SystemBars(navigation = sp.nav)
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f).fillMaxWidth().paper(margin)) { content() }
            Row(Modifier.fillMaxWidth().background(sp.nav).navigationBarsPadding().heightIn(min = 80.dp).height(IntrinsicSize.Min).padding(horizontal = 8.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                phoneItems.forEach { item ->
                    val selected = if (item.section == SchoolSection.MORE) section in moreSections else item.section == section
                    val fg = if (selected) sp.onNavActive else sp.onNav
                    Column(
                        Modifier.weight(1f).fillMaxHeight().clip(sp.controlShape).background(if (selected) sp.navActive else Color.Transparent).selectable(selected, role = Role.Tab) { onSection(item.section) }.padding(vertical = 6.dp),
                        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
                    ) {
                        NavIcon(item.icon, null, if (item.section == SchoolSection.MORE) unread else 0, tint = fg)
                        // Verkleinert sich bei großer Schrift, statt die Nachbarn zu verdrängen.
                        Text(text(item.de, item.en), color = fg, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis, autoSize = TextAutoSize.StepBased(with(LocalDensity.current) { 13.dp.toSp() }, 13.1.sp, 0.1.sp), lineHeight = 16.sp, fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold)
                    }
                }
            }
        }
    }
}

/** „Mehr“ auf dem Handy; [hidden] ist, was die Schule nicht freigibt. */
@Composable
internal fun MoreScreen(text: Copy, unread: Int, username: String, school: String, hidden: Set<SchoolSection>, onOpen: (SchoolSection) -> Unit) {
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(text("Mehr", "More"))
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(sp.page(top = 16.dp)), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SpCard(Modifier.fillMaxWidth(), onClick = { onOpen(SchoolSection.SETTINGS) }) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Avatar(initialsOf(username), 48.dp)
                    Column(Modifier.weight(1f)) {
                        Text(username, fontWeight = FontWeight.Bold, color = sp.text1, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (school.isNotBlank()) Text(school, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Icon(Ico.next, null, tint = sp.text2)
                }
            }
            listOf(
                Triple(SchoolSection.ABSENCES, Ico.absences, text("Fehlzeiten", "Absences")), Triple(SchoolSection.MESSAGES, Ico.messages, text("Nachrichten", "Messages")),
                Triple(SchoolSection.SEARCH, Ico.rooms, text("Suche & Räume", "Search & rooms")), Triple(SchoolSection.COURSES, Ico.edu, "Eduvidual"),
                Triple(SchoolSection.OFFICE, Ico.schedule, text("Sprechstunden", "Office hours")), Triple(SchoolSection.SERVICES, Ico.group, text("Dienste", "Services")),
                Triple(SchoolSection.SETTINGS, Ico.settings, text("Einstellungen", "Settings")),
            ).filter { it.first !in hidden }.forEach { (target, icon, label) ->
                SpCard(Modifier.fillMaxWidth(), onClick = { onOpen(target) }) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        IconBadge(icon, sp.accent, 40.dp)
                        Text(label, Modifier.weight(1f), fontWeight = FontWeight.SemiBold, color = sp.text1)
                        if (target == SchoolSection.MESSAGES && unread > 0) Badge(containerColor = sp.cancelled, contentColor = readableOn(sp.cancelled)) { Text(unread.toString()) }
                        Icon(Ico.next, null, tint = sp.text2)
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}
