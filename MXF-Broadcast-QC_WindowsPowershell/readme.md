# MXF Broadcast QC Scripts – Windows (PowerShell)

Automatisierte Qualitätskontrolle (QC) für `.mxf`-Sendefiles (HD / SDR) unter **Windows** auf Basis von `FFmpeg` und `MediaInfo`.

Die Scripte dienen als schnelle Prüfung ob die Vorgaben zur Anlieferung von Sendefiles an die öffentlich-rechtlichen Sendeanstalten (**ARD, ZDF, ORF, ARTE**) eingehalten werden. Geprüft werden exportierte MXF auf technische Formfehler, Pegelüberschreitungen oder Schnittfehler, **bevor** das Material zur verbindlichen technischen Abnahme ausgeliefert wird. Die Prüfung ist auf HD-Produktionen (`1920×1080`) im SDR-Farbraum (`ITU-R BT.709`) ausgelegt; UHD/4K- sowie HDR-Formate werden nicht berücksichtigt.

---

## 📋 Referenzierte Richtlinien & Normen

* **Technische Produktionsrichtlinien zur Herstellung von Medienproduktionen für ARD, ZDF und ORF (TPR)** – *1. Auflage, November 2025 (Stand: 28.11.2025)*
* **ZDF-Spezifikation für filebasierte Anlieferungen (inkl. ARTE-Anlieferung `ZDF-ARTE-S01`)** – *Version 3.0 (Stand: 06.10.2023)*
* **EBU R128 / ITU-R BS.1770-5** – *Lautheitsnormalisierung und maximaler True-Peak-Pegel*
* **EBU R103** – *Toleranzen für Videopegel und Farbraum (Broadcast Legal Range)*

---

## ⚡ Enthaltene Dateien

| Dateien | Einsatzbereich |
| :--- | :--- |
| **`ARD_ZDF_Fast_QC.ps1`** + **`ARD_ZDF_Fast_QC.bat`** | Schneller Standard-Check ohne Gamut-Prüfung (Dateiname, Start-Timecode `10:00:00:00`, HD-Auflösung, 8–16 diskrete Mono-Spuren, EBU R128, Phasenkorrelation, Schwarzbilder, Tonlöcher). Läuft mit mehrfacher Echtzeitgeschwindigkeit. |
| **`ARD_ZDF_Deep_QC.ps1`** + **`ARD_ZDF_Deep_QC.bat`** | Erweiterter Check inklusive stichprobenartiger YCbCr- & BT.709-RGB-Analyse auf jedem 5. Frame (Alarm ab > 1 % illegaler Pixel). |

> **Hinweis zum 5-Frame-Intervall (Performance-Kompromiss):** Die pixelweise YCbCr- und BT.709-RGB-Analyse ist sehr rechenintensiv und würde bei einer Vollprüfung jedes einzelnen Einzelbildes (25 fps) die Verarbeitungszeit erheblich verlängern. Die stichprobenartige Prüfung **jedes 5. Frames** (alle `0,2 Sekunden`) stellt einen praxisnahen Kompromiss dar: Sie hält die Laufzeit des Deep-QC hoch, erkennt aber zuverlässig anhaltende Gamut- oder Pegelüberschreitungen in einer Szene (lediglich extrem kurze Blitz-Artefakte von 1–4 Frames Dauer könnten dabei durch das Raster fallen).

Für jede geprüfte `.mxf`-Datei wird im selben Ordner ein Textbericht (`*_Fast_QC.txt` bzw. `*_Deep_QC.txt`) erstellt und automatisch im **Editor (Notepad)** geöffnet. Der Report enthält eine Zusammenfassung der Prüfpunkte sowie Details zu Abweichungen.

> **Hinweis zum Audio-Layout:** Die Scripte gehen davon aus, dass auf **Spur 1+2 der Sendeton** liegt; Lautheits-, Tonloch- und Phasenprüfung werden nur auf diesen Spuren durchgeführt. **Dolby 5.1 wird aktuell nicht unterstützt.**

---

## 🛠️ Voraussetzungen & Installation

### 1. Abhängigkeiten installieren (via `winget`)
Öffne die **Eingabeaufforderung (CMD)** oder **PowerShell** und installiere `FFmpeg` sowie `MediaInfo`:

```bat
winget install Gyan.FFmpeg MediaArea.MediaInfo
```
*(Starte danach geöffnete Explorer-/Terminal-Fenster einmal neu, damit die System-Umgebungsvariable `PATH` aktualisiert wird.)*

Für **Deep-QC** wird FFmpeg mit **zscale/libzimg** benötigt.

### 2. Ordner ablegen
1. Lege die vier Dateien (`ARD_ZDF_Fast_QC.ps1`, `ARD_ZDF_Fast_QC.bat`, `ARD_ZDF_Deep_QC.ps1`, `ARD_ZDF_Deep_QC.bat`) gemeinsam an einem dauerhaften Ort ab (z. B. `C:\Tools\MXF-Broadcast-QC_WindowsPowershell\`).
2. **Wichtig:** Die `.bat`-Starter-Dateien und die `.ps1`-Skripte müssen immer **im selben Ordner** liegen – eine manuelle Pfadanpassung ist nicht erforderlich.

### 3. Anwendung im Windows Explorer
* **Per Drag & Drop:** Ziehe eine oder mehrere `.mxf`-Dateien direkt auf `ARD_ZDF_Fast_QC.bat` oder `ARD_ZDF_Deep_QC.bat`.
* **Per Rechtsklick („Senden an“):** Drücke `Win + R`, gib `shell:sendto` ein und bestätige mit Enter. Lege in diesem Ordner Verknüpfungen zu den beiden `.bat`-Dateien ab – anschließend lassen sich `.mxf`-Dateien im Explorer bequem per **Rechtsklick → Senden an** prüfen.

---

## ⚠️ Wichtiger Hinweis (Disclaimer)

Dieses Tool dient der **vorbereitenden technischen Selbstkontrolle** in der Postproduktion. Es ersetzt keine verbindliche Abnahmeprüfung durch zertifizierte Broadcast-QC-Systeme (z. B. *Cube-Tec MXF Legalizer*, *Telestream Vidchecker*, *Interra Baton*) und führt insbesondere **keinen zertifizierten PSE-Test** (Photosensitive Epilepsie nach ITU-R BT.1702) durch.
