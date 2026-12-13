# Schulpult Desktop Preview

Diese Tauri-v2-Vorschau verwendet die gemeinsame Angular-Oberfläche und den Rust-Schulclient über lokale IPC-Befehle. Es werden nur die derzeit im Gateway enthaltenen Bereiche unterstützt. Die Eduvidual-Verbindung liefert derzeit laufende Kurse. Sie bildet noch nicht die vollständige Eduvidual-Integration ab.

Das separate Schulpult-Sync-Konto gleicht Sprache und Darstellung über das vorhandene Firebase-Einstellungsdokument ab. Die Firebase-Anmeldung gilt für die laufende App-Sitzung.

Nach dem Verbinden mit Eduvidual kann der Nutzer einen Ordner für den manuellen Unterlagenabgleich auswählen. Schulpult legt Kursdateien und Markdown-Notizen in der Gliederung nach Schuljahr, Kurs und Abschnitt an. Dateien über 200 MiB erhalten eine Hinweisdokumentation. Vorhandene Dateien haben Vorrang. Ein zeitgesteuerter Abgleich und Aktualisierungen bereits vorhandener Dateien stehen aus.

WebUntis-Anmeldedaten bleiben standardmäßig nur im Speicher. Auf Wunsch speichert die Desktop-App sie für die automatische Anmeldung im Windows-Anmeldeinformationsmanager, im macOS-Schlüsselbund oder im Linux Secret Service. Beim Abmelden deaktiviert die App die Wiederherstellung und entfernt den Schlüsselbundeintrag. Bei einem gesperrten Schlüsselbund zeigt die App einen Fehler und versucht beim nächsten Start erneut, den Eintrag zu entfernen. Eduvidual-Anmeldedaten bleiben nur im Speicher. Die Verbindung zu WebUntis benötigt HTTPS. Die App besitzt einen Infobereich mit Öffnen und Beenden. Ein zweiter Start zeigt das vorhandene Fenster. Der Autostart ist über Gateway-Methoden verfügbar, sofern das Betriebssystem dies unterstützt.

Für lokale Entwicklung werden die Abhängigkeiten des Root-Workspaces sowie die Tauri-Systemvoraussetzungen benötigt. `npm run start:desktop` startet die Angular-Oberfläche und `npm run build:desktop` erstellt sie. Tauri kann aus `apps/desktop` mit `npx tauri dev` beziehungsweise `npx tauri build` gestartet werden. Die App-ID ist ausdrücklich eine Vorschau. Paketierung und signierte Updates sind nicht eingerichtet und dürfen nicht als Release verwendet werden.
