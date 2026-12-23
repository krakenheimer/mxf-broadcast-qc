# MXF Broadcast QC – macOS Workflows

Automatisierte Qualitätskontrolle (QC) für `.mxf`-Sendefiles (HD / SDR) unter **macOS** auf Basis von `FFmpeg` und `MediaInfo`.

Die Workflows dienen als schnelle Prüfung ob die Vorgaben zur Anlieferung von Sendefiles an die öffentlich-rechtlichen Sendeanstalten (**ARD, ZDF, ORF, ARTE**) eingehalten werden. Geprüft werden exportierte MXF auf technische Formfehler, Pegelüberschreitungen oder Schnittfehler, **bevor** das Material zur verbindlichen technischen Abnahme ausgeliefert wird. Die Prüfung ist auf HD-Produktionen (`1920×1080`) im SDR-Farbraum (`ITU-R BT.709`) ausgelegt; UHD/4K- sowie HDR-Formate werden nicht berücksichtigt.

---

## 📋 Referenzierte Richtlinien & Normen

* **Technische Produktionsrichtlinien zur Herstellung von Medienproduktionen für ARD, ZDF und ORF (TPR)** – *1. Auflage, November 2025 (Stand: 28.11.2025)*
* **ZDF-Spezifikation für filebasierte Anlieferungen (inkl. ARTE-Anlieferung `ZDF-ARTE-S01`)** – *Version 3.0 (Stand: 06.10.2023)*
* **EBU R128 / ITU-R BS.1770-5** – *Lautheitsnormalisierung und maximaler True-Peak-Pegel*
* **EBU R103** – *Toleranzen für Videopegel und Farbraum (Broadcast Legal Range)*

---

## ⚡ Enthaltene Workflows

| Datei | Einsatzbereich |
| :--- | :--- |
| **`ARD_ZDF_Fast_QC.workflow`** | Fertige macOS-Schnellaktion für den schnellen Standard-Check ohne Gamut-Prüfung (Dateiname, Start-Timecode `10:00:00:00`, HD-Auflösung, 8–16 diskrete Mono-Spuren, EBU R128, Phasenkorrelation, Schwarzbilder, Tonlöcher). Läuft mit mehrfacher Echtzeitgeschwindigkeit. |
| **`ARD_ZDF_Deep_QC.workflow`** | Fertige macOS-Schnellaktion für den erweiterten Check inklusive stichprobenartiger YCbCr- & BT.709-RGB-Analyse auf jedem 5. Frame (Alarm ab > 1 % illegaler Pixel). |

> **Hinweis zum 5-Frame-Intervall (Performance-Kompromiss):** Die pixelweise YCbCr- und BT.709-RGB-Analyse ist sehr rechenintensiv und würde bei einer Vollprüfung jedes einzelnen Einzelbildes (25 fps) die Verarbeitungszeit erheblich verlängern. Die stichprobenartige Prüfung **jedes 5. Frames** (alle `0,2 Sekunden`) stellt einen praxisnahen Kompromiss dar: Sie hält die Laufzeit des Deep-QC hoch, erkennt aber zuverlässig anhaltende Gamut- oder Pegelüberschreitungen in einer Szene (lediglich extrem kurze Blitz-Artefakte von 1–4 Frames Dauer könnten dabei durch das Raster fallen).

Für jede geprüfte `.mxf`-Datei wird im selben Ordner ein Textbericht (`*_Fast_QC.txt` bzw. `*_Deep_QC.txt`) erstellt und automatisch in **TextEdit** geöffnet. Der Report enthält eine Zusammenfassung der Prüfpunkte sowie Details zu Abweichungen.

> **Hinweis zum Audio-Layout:** Die Workflows gehen davon aus, dass auf **Spur 1+2 der Sendeton** liegt; Lautheits-, Tonloch- und Phasenprüfung werden nur auf diesen Spuren durchgeführt. **Dolby 5.1 wird aktuell nicht unterstützt.**

---

## 🛠️ Voraussetzungen & Installation

### 1. Abhängigkeiten installieren (via [Homebrew](https://brew.sh))
Öffne das **Terminal** und installiere `ffmpeg-full` sowie `mediainfo` (optional `bmx` für `mxf2raw`):

```bash
brew install ffmpeg-full mediainfo
```

> **Hinweis zu Homebrew:** Das Standard-`ffmpeg` wird ohne `--enable-libzimg` gebaut. Für **Deep-QC** wird daher `ffmpeg-full` benötigt, da dieses `zscale/libzimg` enthält.

### 2. Schnellaktionen installieren
1. Kopiere die beiden Automator-Pakete **`ARD_ZDF_Fast_QC.workflow`** und **`ARD_ZDF_Deep_QC.workflow`** aus dem Ordner `MXF-Broadcast-QC_MacOS/` in folgenden Benutzerordner:
   ```text
   ~/Library/Services/
   ```
   *(Tipp: Im Finder `Cmd + Shift + G` drücken, `~/Library/Services` eingeben und die beiden `.workflow`-Pakete dort hineinziehen – alternativ genügt ein Doppelklick auf die jeweilige `.workflow`-Datei und ein Klick auf **„Installieren“**).*
2. *Hinweis beim ersten Ausführen:* Falls macOS Gatekeeper die heruntergeladene Schnellaktion beim ersten Start blockiert, öffne **Systemeinstellungen → Datenschutz & Sicherheit** und bestätige unten mit **„Dennoch öffnen“**.

### 3. Anwendung im Finder
Markiere eine oder mehrere `.mxf`-Dateien im Finder, mache einen **Rechtsklick → Schnellaktionen** und wähle den gewünschten QC-Check aus. Nach Abschluss erscheint eine macOS-Systembenachrichtigung und der Report öffnet sich automatisch.

---

## ⚠️ Wichtiger Hinweis (Disclaimer)

Dieses Tool dient der **vorbereitenden technischen Selbstkontrolle** in der Postproduktion. Es ersetzt keine verbindliche Abnahmeprüfung durch zertifizierte Broadcast-QC-Systeme (z. B. *Cube-Tec MXF Legalizer*, *Telestream Vidchecker*, *Interra Baton*) und führt insbesondere **keinen zertifizierten PSE-Test** (Photosensitive Epilepsie nach ITU-R BT.1702) durch.
