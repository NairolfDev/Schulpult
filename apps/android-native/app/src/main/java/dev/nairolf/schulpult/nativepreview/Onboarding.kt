package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.nairolf.schulpult.nativepreview.platform.UntisQr
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** Jeder Anmeldeschritt: zentrierter Screen mit großer Überschrift, Fortschrittspunkten und optionalem Zurück. */
@Composable
internal fun OnboardingFrame(
    step: Int, title: String, subtitle: String?, text: Copy, onBack: (() -> Unit)? = null, onLanguage: (() -> Unit)? = null, logo: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    SystemBars(sp.canvas, sp.canvas)
    Box(Modifier.fillMaxSize().paper(margin = false).statusBarsPadding().navigationBarsPadding().imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            if (onBack != null) IconButton(onBack) { Icon(Ico.arrowBack, text("Zurück", "Back"), tint = sp.text1) }
            Spacer(Modifier.weight(1f))
            if (onLanguage != null) SoftButton(if (text.english) "DE" else "EN", onLanguage, modifier = Modifier.padding(end = 8.dp))
        }
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 56.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
        ) {
            Column(Modifier.widthIn(max = 460.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (logo) SchulpultLogo(88.dp) else Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    repeat(6) { Box(Modifier.size(width = if (it == step) 22.dp else 8.dp, height = 8.dp).clip(CircleShape).background(if (it <= step) sp.accent else sp.border)) }
                }
                Spacer(Modifier.height(4.dp))
                Text(title, style = MaterialTheme.typography.headlineLarge, color = sp.text1, textAlign = TextAlign.Center)
                if (subtitle != null) Text(subtitle, color = sp.text2, textAlign = TextAlign.Center, fontSize = 16.sp)
                Spacer(Modifier.height(6.dp))
                content()
            }
        }
    }
}

/** Willkommen -> Schule suchen -> Zugangsdaten (oder QR). */
@Composable
internal fun LoginFlow(text: Copy, busy: Boolean, error: String, onCancel: (() -> Unit)?, onLanguage: () -> Unit, onLogin: (Credentials, Boolean) -> Unit) {
    var step by remember { mutableIntStateOf(if (onCancel != null) 1 else 0) } // 0 Willkommen, 1 Schule, 2 Zugang
    var server by remember { mutableStateOf("") }
    var school by remember { mutableStateOf("") }
    var schoolName by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var qr by remember { mutableStateOf("") }
    var qrMode by remember { mutableStateOf(false) }
    var scanning by remember { mutableStateOf(false) }
    var keepLogin by remember { mutableStateOf(true) }
    val qrCredentials = if (qrMode) UntisQr.parse(qr) else null

    when (step) {
        0 -> OnboardingFrame(0, "Schulpult", text("Dein Stundenplan, deine Aufgaben und Noten an einem Ort.", "Your timetable, tasks and grades in one place."), text, onLanguage = onLanguage, logo = true) {
            Spacer(Modifier.height(16.dp))
            PrimaryButton(text("Los geht's", "Get started"), { step = 1 })
        }
        1 -> OnboardingFrame(1, text("Schule suchen", "Find your school"), text("Name oder Ort deiner Schule bei WebUntis.", "Name or city of your school on WebUntis."), text, onBack = { if (onCancel != null) onCancel() else step = 0 }, onLanguage = onLanguage) {
            var query by remember { mutableStateOf("") }
            var hits by remember { mutableStateOf<List<SchoolHit>>(emptyList()) }
            var searchNote by remember { mutableStateOf("") }
            LaunchedEffect(query) {
                hits = emptyList(); searchNote = ""
                if (query.trim().length < 3) return@LaunchedEffect
                delay(350)
                try {
                    hits = withContext(Dispatchers.IO) { SchoolSearch.search(query) }
                    if (hits.isEmpty()) searchNote = text("Keine Schule gefunden.", "No school found.")
                } catch (cancelled: CancellationException) { throw cancelled
                } catch (_: SchoolSearch.TooMany) { searchNote = text("Zu viele Treffer – bitte genauer suchen.", "Too many results – please be more specific.")
                } catch (_: Exception) { searchNote = text("Schulsuche nicht erreichbar.", "School search unavailable.") }
            }
            SpField(query, { query = it }, text("Schule suchen (Name oder Ort)", "Search school (name or city)"), enabled = !busy)
            if (searchNote.isNotEmpty()) Text(searchNote, color = sp.text2)
            hits.forEach { hit ->
                SpCard(Modifier.fillMaxWidth(), onClick = { if (!busy) { server = hit.server; school = hit.loginName; schoolName = hit.name; qrMode = false; step = 2 } }) {
                    Text(hit.name, fontWeight = FontWeight.Bold, color = sp.text1)
                    if (hit.address.isNotBlank()) Text(hit.address, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                }
            }
            TextButton({ qrMode = true; step = 2 }, enabled = !busy) { Text(text("Stattdessen mit QR-Code anmelden", "Sign in with a QR code instead")) }
        }
        else -> OnboardingFrame(2, text("Anmelden", "Sign in"), if (qrMode) text("Scanne den QR-Code aus WebUntis (Profil, Freigaben).", "Scan the QR code from WebUntis (profile, sharing).") else schoolName.ifBlank { school },
            text, onBack = { step = 1; password = ""; qr = "" }, onLanguage = onLanguage) {
            if (qrMode) {
                if (scanning) QrCamera(text.english, onResult = { qr = it; scanning = false }, onClose = { scanning = false })
                else OutlinedButton({ scanning = true }, enabled = !busy, shape = sp.controlShape) { Text(text("QR-Code scannen", "Scan QR code")) }
                SpField(qr, { qr = it }, text("WebUntis-QR-Link", "WebUntis QR link"), secret = true, enabled = !busy)
                if (qr.isNotEmpty() && qrCredentials == null) Text(text("Der QR-Link ist ungültig.", "The QR link is invalid."), color = sp.cancelled)
                TextButton({ qrMode = false; scanning = false; qr = ""; if (school.isBlank()) step = 1 }, enabled = !busy) { Text(text("Mit Passwort anmelden", "Use password")) }
            } else {
                SpField(username, { username = it }, text("Benutzername", "Username"), enabled = !busy)
                SpField(password, { password = it }, text("Passwort", "Password"), secret = true, enabled = !busy)
                TextButton({ qrMode = true }, enabled = !busy) { Text(text("Mit QR-Code anmelden", "Use QR code")) }
            }
            SwitchRow(text("Anmeldung merken", "Stay signed in"), text("Verschlüsselt auf diesem Gerät. Nur so sind deine Daten beim Öffnen sofort da.", "Encrypted on this device. Needed to show your data right away when you open the app."), keepLogin) { keepLogin = it }
            if (error.isNotEmpty()) Text(error, color = sp.cancelled)
            val valid = if (qrMode) qrCredentials != null else listOf(server, school, username, password).all(String::isNotBlank)
            PrimaryButton(if (busy) text("Verbindung wird hergestellt …", "Connecting …") else text("Verbinden", "Connect"), enabled = valid && !busy, onClick = {
                val login = if (qrMode) {
                    val parsed = qrCredentials ?: return@PrimaryButton
                    Credentials(parsed.server, parsed.school, parsed.username, "", parsed.secret)
                } else Credentials(server.trim(), school.trim(), username.trim(), password)
                password = ""; qr = ""
                onLogin(login, keepLogin)
            })
            if (busy) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent)
        }
    }
}

@Composable
internal fun EduvidualStep(text: Copy, busy: Boolean, failed: Boolean, onConnect: (String, String, Boolean) -> Unit, onSkip: (() -> Unit)?, canRemember: Boolean = true, onBrowser: ((remember: Boolean) -> Unit)? = null) {
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var keep by remember { mutableStateOf(true) }
    val body: @Composable ColumnScope.() -> Unit = {
        SpField(username, { username = it }, text("Benutzername", "Username"), enabled = !busy)
        SpField(password, { password = it }, text("Passwort", "Password"), secret = true, enabled = !busy)
        if (canRemember) SwitchRow(text("Anmeldung merken", "Stay signed in"), text("Verschlüsselt auf diesem Gerät.", "Encrypted on this device."), keep) { keep = it }
        if (failed) Text(text("Eduvidual konnte nicht verbunden werden.", "Could not connect to Eduvidual."), color = sp.cancelled)
        PrimaryButton(text("Eduvidual verbinden", "Connect Eduvidual"), enabled = !busy && username.isNotBlank() && password.isNotBlank(), onClick = {
            val input = password; password = ""; onConnect(username.trim(), input, keep && canRemember)
        })
        if (onBrowser != null) {
            SoftButton(text("Im Browser anmelden (Bildungsportal)", "Sign in with browser (Bildungsportal)"), { onBrowser(keep && canRemember) }, Modifier.fillMaxWidth(), enabled = !busy, icon = Ico.openInNew)
            Text(text("Danach kommst du in die App zurück. Fragt das Handy, womit der Link geöffnet werden soll, wähle Schulpult.", "Afterwards you return to the app. If your phone asks which app should open the link, choose Schulpult."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
        if (onSkip != null) TextButton(onSkip, enabled = !busy) { Text(text("Überspringen", "Skip")) }
        if (busy) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent)
    }
    if (onSkip != null) OnboardingFrame(3, text("Eduvidual verbinden", "Connect Eduvidual"), text("Optional: für Abgaben, Tests und Unterlagen. Geht auch später in den Einstellungen.", "Optional: for assignments, quizzes and materials. You can also do this later."), text, content = body)
    else Column(Modifier.fillMaxSize()) {
        ScreenHeader("Eduvidual", text("Für Abgaben, Tests und Unterlagen.", "For assignments, quizzes and materials."))
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(sp.page(top = 14.dp, bottom = 24.dp)).widthIn(max = 480.dp)) {
            SpCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp), content = body)
            }
        }
    }
}

@Composable
internal fun AccountStep(text: Copy, busy: Boolean, failed: Boolean, email: String, onEmail: (String) -> Unit, password: String, onPassword: (String) -> Unit, onConnect: () -> Unit, onSkip: () -> Unit) {
    OnboardingFrame(4, text("Schulpult-Konto", "Schulpult account"), text("Optional: gleicht Sprache, Notenbuch und Planer mit deinen anderen Geräten ab.", "Optional: syncs language, grade book and planner with your other devices."), text) {
        SpField(email, onEmail, text("E-Mail-Adresse", "Email address"), keyboardType = androidx.compose.ui.text.input.KeyboardType.Email, enabled = !busy)
        SpField(password, onPassword, text("Passwort", "Password"), secret = true, enabled = !busy)
        if (failed) Text(text("Das Konto konnte nicht verbunden werden.", "Could not connect the account."), color = sp.cancelled)
        PrimaryButton(text("Verbinden", "Connect"), enabled = !busy && email.isNotBlank() && password.isNotEmpty(), onClick = onConnect)
        TextButton(onSkip, enabled = !busy) { Text(text("Überspringen", "Skip")) }
        if (busy) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent)
    }
}

@Composable
internal fun OnboardingDoneStep(text: Copy, username: String, school: String, eduConnected: Boolean, syncConnected: Boolean, onDone: () -> Unit) {
    OnboardingFrame(
        5,
        text("Alles bereit!", "You're all set!"),
        text("Schulpult ist eingerichtet und bereit für deinen Schultag.", "Schulpult is set up and ready for your school day."),
        text,
    ) {
        SpCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Avatar(initialsOf(username), 44.dp)
                    Column(Modifier.weight(1f)) {
                        Text(username, fontWeight = FontWeight.Bold, color = sp.text1)
                        if (school.isNotBlank()) Text(school, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                    Icon(Ico.checkCircle, null, tint = sp.success)
                }
                HorizontalDivider(color = sp.border)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Ico.edu, null, Modifier.size(20.dp), tint = if (eduConnected) sp.success else sp.text2)
                    Text("Eduvidual", Modifier.weight(1f), color = sp.text1)
                    StatusPill(if (eduConnected) text("Verbunden", "Connected") else text("Optional", "Optional"), if (eduConnected) sp.success else sp.text2)
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Ico.person, null, Modifier.size(20.dp), tint = if (syncConnected) sp.success else sp.text2)
                    Text(text("Schulpult-Konto", "Schulpult account"), Modifier.weight(1f), color = sp.text1)
                    StatusPill(if (syncConnected) text("Verbunden", "Connected") else text("Optional", "Optional"), if (syncConnected) sp.success else sp.text2)
                }
            }
        }
        Spacer(Modifier.height(6.dp))
        PrimaryButton(text("Zu Schulpult", "Open Schulpult"), onDone)
    }
}

