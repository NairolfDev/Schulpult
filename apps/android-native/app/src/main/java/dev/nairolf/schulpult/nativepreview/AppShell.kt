package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

internal enum class SchoolSection { HOME, TIMETABLE, COURSES, PLANNER, GRADES, ABSENCES, MESSAGES, SEARCH, SETTINGS, MORE }

/** Ziele, die auf dem Handy unter „Mehr“ liegen. */
internal val moreSections = setOf(SchoolSection.MORE, SchoolSection.COURSES, SchoolSection.ABSENCES, SchoolSection.MESSAGES, SchoolSection.SEARCH, SchoolSection.SETTINGS)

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
)

@Composable
private fun NavIcon(icon: ImageVector, label: String, badge: Int) {
    if (badge > 0) BadgedBox(badge = { Badge(containerColor = sp.cancelled, contentColor = androidx.compose.ui.graphics.Color.White) { Text(if (badge > 9) "9+" else badge.toString()) } }) { Icon(icon, label) }
    else Icon(icon, label)
}

/** Rahmen der App: Handy mit unterer Leiste, breit mit linker Seitenleiste. */
@Composable
internal fun AppShell(wide: Boolean, section: SchoolSection, text: Copy, unread: Int, initials: String, enabled: Boolean, onSection: (SchoolSection) -> Unit, content: @Composable () -> Unit) {
    if (wide) {
        Row(Modifier.fillMaxSize().background(sp.canvas)) {
            Column(Modifier.width(248.dp).fillMaxHeight().background(sp.surface).statusBarsPadding().navigationBarsPadding().padding(12.dp)) {
                Row(Modifier.padding(start = 6.dp, top = 6.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    SchulpultLogo(36.dp)
                    Text("Schulpult", fontWeight = FontWeight.Bold, fontSize = 20.sp, color = sp.text1)
                }
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).border(1.dp, sp.border, RoundedCornerShape(16.dp)).clickable(enabled = enabled) { onSection(SchoolSection.SEARCH) }.padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Ico.search, null, Modifier.size(20.dp), tint = sp.text1)
                    Text(text("Suche", "Search"), Modifier.padding(start = 10.dp).weight(1f), color = sp.text1)
                    Text(text("Strg K", "Ctrl K"), color = sp.text3, fontSize = 12.sp)
                }
                Spacer(Modifier.height(12.dp))
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    sideItems.forEach { item ->
                        val selected = item.section == section
                        Row(
                            Modifier.fillMaxWidth().clip(CircleShape).background(if (selected) sp.accent.copy(alpha = 0.15f) else androidx.compose.ui.graphics.Color.Transparent)
                                .clickable(enabled = enabled) { onSection(item.section) }.padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            NavIcon(item.icon, text(item.de, item.en), if (item.section == SchoolSection.MESSAGES) unread else 0)
                            Text(text(item.de, item.en), color = if (selected) sp.accent else sp.text1, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
                        }
                    }
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    IconButton({ onSection(SchoolSection.SETTINGS) }, enabled = enabled) { Icon(Ico.settings, text("Einstellungen", "Settings"), tint = if (section == SchoolSection.SETTINGS) sp.accent else sp.text1) }
                    Avatar(initials, 40.dp, Modifier.clickable { onSection(SchoolSection.SETTINGS) })
                }
            }
            Box(Modifier.width(1.dp).fillMaxHeight().background(sp.border))
            Box(Modifier.weight(1f).fillMaxHeight().statusBarsPadding().navigationBarsPadding()) { content() }
        }
    } else {
        Scaffold(
            containerColor = sp.canvas,
            contentWindowInsets = WindowInsets(0),
            bottomBar = {
                NavigationBar(containerColor = sp.surface, tonalElevation = 0.dp) {
                    phoneItems.forEach { item ->
                        val selected = if (item.section == SchoolSection.MORE) section in moreSections else item.section == section
                        NavigationBarItem(
                            selected = selected, enabled = enabled, onClick = { onSection(item.section) },
                            icon = { NavIcon(item.icon, text(item.de, item.en), if (item.section == SchoolSection.MORE) unread else 0) },
                            label = { Text(text(item.de, item.en), maxLines = 1) },
                            colors = NavigationBarItemDefaults.colors(indicatorColor = sp.accent.copy(alpha = 0.15f), selectedIconColor = sp.accent, selectedTextColor = sp.accent, unselectedIconColor = sp.text2, unselectedTextColor = sp.text2),
                        )
                    }
                }
            },
        ) { padding -> Box(Modifier.fillMaxSize().padding(padding).statusBarsPadding()) { content() } }
    }
}

/** „Mehr“ auf dem Handy: Fehlzeiten, Nachrichten, Suche, Eduvidual, Einstellungen, Profil. */
@Composable
internal fun MoreScreen(text: Copy, unread: Int, username: String, school: String, onOpen: (SchoolSection) -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        ScreenHeader(text("Mehr", "More"))
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SpCard(Modifier.fillMaxWidth(), onClick = { onOpen(SchoolSection.SETTINGS) }) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Avatar(initialsOf(username), 48.dp)
                    Column(Modifier.weight(1f)) {
                        Text(username, fontWeight = FontWeight.Bold, color = sp.text1)
                        if (school.isNotBlank()) Text(school, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                    Icon(Ico.next, null, tint = sp.text3)
                }
            }
            listOf(
                Triple(SchoolSection.ABSENCES, Ico.absences, text("Fehlzeiten", "Absences")), Triple(SchoolSection.MESSAGES, Ico.messages, text("Nachrichten", "Messages")),
                Triple(SchoolSection.SEARCH, Ico.rooms, text("Suche & Räume", "Search & rooms")), Triple(SchoolSection.COURSES, Ico.edu, "Eduvidual"),
                Triple(SchoolSection.SETTINGS, Ico.settings, text("Einstellungen", "Settings")),
            ).forEach { (target, icon, label) ->
                SpCard(Modifier.fillMaxWidth(), onClick = { onOpen(target) }) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Box(Modifier.size(40.dp).clip(RoundedCornerShape(12.dp)).background(sp.accent.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) { Icon(icon, null, tint = sp.accent) }
                        Text(label, Modifier.weight(1f), fontWeight = FontWeight.SemiBold, color = sp.text1)
                        if (target == SchoolSection.MESSAGES && unread > 0) Badge(containerColor = sp.cancelled, contentColor = androidx.compose.ui.graphics.Color.White) { Text(unread.toString()) }
                        Icon(Ico.next, null, tint = sp.text3)
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
        }
    }
}
