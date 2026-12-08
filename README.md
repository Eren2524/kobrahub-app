# KobraHub

Eigene iPhone-App für den **Anycubic Kobra 4**:
- **Drucker:** Kamera, Fortschritt, Restzeit, Temperaturen, Pause/Weiter/Abbrechen
- **Bibliothek:** Printables und Thingiverse durchsuchen
- **Slicer:** in der App einstellen, auf dem Claude-PC slicen lassen
- **Drucken:** direkt aus der App
- **Import:** STL/3MF aus Dateien, Safari, MakerWorld-Downloads usw. mit „KobraHub“ öffnen

```
iPhone (KobraHub)  ──Tailscale──>  Claude-PC
                                    ├─ KobraHub-Server  (Port 8939: Bibliothek, Slicer, Aufträge)
                                    ├─ OrcaSlicer / Anycubic Slicer Next (Kommandozeile)
                                    └─ FarolPrint-Brücke (Port 7125) ──LAN──> Kobra 4
```

## Einrichtung

### 1. Kobra 4 in den LAN-Modus
Am Drucker unter **Einstellungen → LAN-Modus** einschalten und die IP-Adresse notieren.
Achtung: Danach funktioniert die Anycubic-Cloud-App nicht mehr. Ab dann übernimmt KobraHub.

### 2. Drucker-Brücke FarolPrint auf dem Claude-PC
1. **Docker Desktop** installieren: `winget install Docker.DockerDesktop`, danach neu starten.
2. FarolPrint holen: https://github.com/riccardoalv/farolprint
3. Im FarolPrint-Ordner ausführen: `docker compose -f infra/docker-compose.prod.yml up -d`
   Vorher `.env` anlegen, wie in deren README beschrieben (`BETTER_AUTH_URL=http://localhost:7100`).
4. `http://localhost:7100` öffnen, Konto anlegen und den Kobra 4 per IP hinzufügen.
   Die Zugangsdaten holt FarolPrint automatisch.
5. Der Drucker ist jetzt als Moonraker-Drucker auf Port **7125** erreichbar.

### 3. KobraHub-Server
1. Den Ordner `server` auf den Claude-PC kopieren, z. B. nach `C:\KobraHub`.
2. In PowerShell ausführen: `powershell -ExecutionPolicy Bypass -File install.ps1`
   Das Skript installiert Python, die Pakete und bei Bedarf OrcaSlicer.
   Es richtet außerdem Firewall und Autostart ein.
3. Im Serverfenster stehen der **API-Schlüssel** und der Port.
4. Einstellungen stehen in `config.json` und werden beim ersten Start angelegt:

| Feld | Bedeutung |
|---|---|
| `moonraker_url` | Adresse der FarolPrint-Brücke (Standard `http://127.0.0.1:7125`) |
| `moonraker_api_key` | nur nötig, wenn du in FarolPrint API-Schlüssel aktiviert hast |
| `slicer_exe` | leer = automatisch suchen |
| `printer_profile`, `filament_profile`, `process_profiles` | Profilnamen genau wie im Slicer |
| `thingiverse_token` | optional, für die Thingiverse-Suche (kostenlos unter thingiverse.com/developers) |

Die Seite `http://localhost:8939/api/slicer/check?key=DEINSCHLÜSSEL` zeigt, ob Slicer und Kobra-4-Profile gefunden werden.
Tauchen dort Profile als `missing` auf, die richtigen Namen aus `kobra4_printers` / `kobra4_processes` in `config.json` eintragen.

### 4. App
1. Die IPA aus den GitHub-Releases über SideStore/Feather installieren.
2. In der App unter **Einstellungen** eintragen:
   - Tailscale-Adresse vom Claude-PC, z. B. `http://100.x.y.z:8939`
   - den API-Schlüssel
3. **Verbindung testen** drücken. Alle drei Punkte sollten ✓ zeigen.

## Hinweise
- Gedruckt wird **nur nach Bestätigung** („Bett leer & Filament drin?“).
- Die Printables-Suche nutzt deren inoffizielle Schnittstelle und kann sich ändern.
  Notfalls Modell im Browser laden und mit KobraHub öffnen.
- MakerWorld hat keine öffentliche Schnittstelle. Dort die STL laden und per „Teilen → KobraHub“ öffnen.
