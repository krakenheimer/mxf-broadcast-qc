# MXF Broadcast QC Scripts (ARD / ZDF / ORF / ARTE)

Automatisierte Qualitätskontrolle (QC) für `.mxf`-Sendefiles (HD / SDR) unter **macOS** und **Windows** auf Basis von `FFmpeg` und `MediaInfo`.

Die Scripte dienen als schnelle Prüfung ob die Vorgaben zur Anlieferung von Sendefiles an die öffentlich-rechtlichen Sendeanstalten (**ARD, ZDF, ORF, ARTE**) eingehalten werden. Geprüft werden exportierte MXF auf technische Formfehler, Pegelüberschreitungen oder Schnittfehler, **bevor** das Material zur verbindlichen technischen Abnahme ausgeliefert wird. Die Prüfung ist auf HD-Produktionen (`1920×1080`) im SDR-Farbraum (`ITU-R BT.709`) ausgelegt; UHD/4K- sowie HDR-Formate werden nicht berücksichtigt.

---

## 📋 Referenzierte Richtlinien & Normen

Die Prüfparameter orientieren sich an den aktuellen technischen Vorgaben der deutschen, österreichischen und deutsch-französischen öffentlich-rechtlichen Rundfunkanstalten:

* **Technische Produktionsrichtlinien zur Herstellung von Medienproduktionen für ARD, ZDF und ORF (TPR)** – *1. Auflage, November 2025 (Stand: 28.11.2025)*
* **ZDF-Spezifikation für filebasierte Anlieferungen (inkl. ARTE-Anlieferung `ZDF-ARTE-S01`)** – *Version 3.0 (Stand: 06.10.2023)*
* **EBU R128 / ITU-R BS.1770-5** – *Lautheitsnormalisierung und maximaler True-Peak-Pegel*
* **EBU R103** – *Toleranzen für Videopegel und Farbraum (Broadcast Legal Range)*

---

## 🔍 Was wird geprüft?

Für jede geprüfte `.mxf`-Datei wird automatisch ein detaillierter Textbericht (`*_Fast_QC.txt` bzw. `*_Deep_QC.txt`) mit exakten Timecode-Angaben (25-fps-Basis) erstellt und direkt im Texteditor geöffnet.

### 1. Container, Video & Timecode
* **Container-Profil:** Prüfung auf **MXF OP1a**.
* **Dateiname:** Kontrolle auf unerlaubte Zeichen (Leerzeichen, Umlaute oder Sonderzeichen).
* **Start-Timecode:** Kontrolle auf exakten Sendebeginn bei `10:00:00:00` (ohne technischen Vorspann oder Vor-/Nachlauf gemäß TPR 2025 / ZDF v3.0).
* **Video-Parameter:** Auslesen von Codec (z. B. AVC-Intra 100 / XDCAM HD422), Prüfung auf HD-Auflösung (`1920x1080`), Bildrate (`25 fps`) und Halbbilddominanz (`1080i/25` vs. `1080p/25`, inkl. Hinweis zur unterschiedlichen Akzeptanz bei ZDF vs. ARD/ARTE).

### 2. Audio-Layout (inkl. ARD & ARTE) & EBU R128 Lautheit
* **Spur-Struktur:** Prüfung auf **48 kHz** Abtastrate und **diskrete Mono-Tracks** (`CHCOUNT=1`) mit **mindestens 8 bis maximal 16** (geradzahligen) Audiospuren. Damit deckt das Skript sowohl die **ARD-Profile (`ARD_ZDF_HDF`)** als auch die strengen **ARTE-Anliefervorgaben (`ZDF-ARTE-S01`)** ab, bei denen zwingend mindestens 8 diskrete Mono-Kanäle gefordert sind.
* **Programmlautheit (Integrated Loudness):** Sollwert `-23.0 LUFS` (Toleranz `±0.5 LU`).
* **Spitzenpegel (Maximum True Peak):** Maximal `-1.0 dBTP`.
* **Dynamikumfang (Loudness Range / LRA):** Maximal `20.0 LU`.
* **Short-Form-Check (< 30 Sekunden):** Zusätzliche Prüfung der *Maximum Short-Term Loudness* auf maximal `-18.0 LUFS` (gemäß EBU R128 S1 für Trailer/Promos).
* **Mono-Kompatibilität (Phasenlage):** Berechnung des durchschnittlichen Korrelationsgrades zwischen Spur 1 (L) und Spur 2 (R) zur Erkennung von Verpolungen (`Korrelation < 0`).

> **Hinweis zum Audio-Layout:** Die Scripte gehen davon aus, dass auf **Spur 1+2 der Sendeton** liegt; Lautheits-, Tonloch- und Phasenprüfung werden nur auf diesen Spuren durchgeführt. **Dolby 5.1 wird aktuell nicht unterstützt.**

### 3. Bild- & Tonfehler-Erkennung
* **Schwarzbilder (`blackdetect`):** Erkennt Schwarzblenden oder unabsichtliche Lücken ab `0.5 Sekunden` Dauer und listet *TC In*, *TC Out* und Dauer auf.
* **Tonlöcher (`silencedetect`):** Erkennt digitale Stille (`< -60 dBFS`) ab `2.0 Sekunden` Dauer mit exaktem Timecode.

### 4. Gamut / Legal Range Check *(nur in der `Deep-QC`-Variante)*
* **YCbCr- & BT.709-RGB-Analyse (`signalstats`):** Prüft jeden 5. Frame sowohl im nativen **YCbCr-Farbraum** (Luminanz `16–235`, Chrominanz `16–240`) als auch nach einer Matrix-Rückrechnung im **ITU-R BT.709 RGB-Farbraum** (`0–100 %` / `16–235`). Dadurch werden auch hochgesättigte Farben und Grafiken erkannt, die in YCbCr noch gültig erscheinen, aber bei der RGB-Darstellung clippen. Schlägt Alarm, sobald mehr als **1 % der Bildfläche** eines Frames außerhalb des zulässigen Bereichs liegt (Toleranzgrenze nach EBU R103), und gibt konkrete Einstellhinweise für gängige Schnittprogramme (*Avid Safe Color Limiter*, *Premiere Video Limiter*, *DaVinci Resolve Gamut Limiter*) aus.

> **Hinweis zum 5-Frame-Intervall (Performance-Kompromiss):** Die pixelweise YCbCr- und BT.709-RGB-Analyse ist sehr rechenintensiv und würde bei einer Vollprüfung jedes einzelnen Einzelbildes (25 fps) die Verarbeitungszeit erheblich verlängern. Die stichprobenartige Prüfung **jedes 5. Frames** (alle `0,2 Sekunden`) stellt einen praxisnahen Kompromiss dar: Sie hält die Laufzeit des Deep-QC hoch, erkennt aber zuverlässig anhaltende Gamut- oder Pegelüberschreitungen in einer Szene (lediglich extrem kurze Blitz-Artefakte von 1–4 Frames Dauer könnten dabei durch das Raster fallen).

---

## ⚡ Enthaltene Dateien & Ordner

| Variante | macOS (`MXF-Broadcast-QC_MacOS/`) | Windows (`MXF-Broadcast-QC_WindowsPowershell/`) | Einsatzbereich |
| :--- | :--- | :--- | :--- |
| **Fast-QC** | `ARD_ZDF_Fast_QC.workflow` | `ARD_ZDF_Fast_QC.ps1` + `ARD_ZDF_Fast_QC.bat` | Schneller Standard-Check (Dateiname, Timecode, HD-Auflösung, 8–16 Spuren, EBU R128, Phase, Schwarzbilder, Tonlöcher). Läuft mit mehrfacher Echtzeitgeschwindigkeit. |
| **Deep-QC** | `ARD_ZDF_Deep_QC.workflow` | `ARD_ZDF_Deep_QC.ps1` + `ARD_ZDF_Deep_QC.bat` | Erweiterter Check inklusive stichprobenartiger YCbCr-Gamut-Analyse auf jedem 5. Frame. |

---

## 🛠️ Voraussetzungen & Installation

### 1. Abhängigkeiten installieren
Beide Plattformen benötigen **FFmpeg** (inkl. `ffprobe`) und **MediaInfo** (optional `mxf2raw` aus den BBC bmx-Tools für tiefere MXF-Header-Checks):

* **macOS (via [Homebrew](https://brew.sh)):**
  ```bash
  brew install ffmpeg-full mediainfo
  ```
* **Windows (via `winget` in PowerShell / Eingabeaufforderung):**
  ```bat
  winget install Gyan.FFmpeg MediaArea.MediaInfo
  ```

### 2. Einrichtung unter macOS (Finder → Schnellaktionen)
1. Lade das Repository herunter und öffne den Ordner `MXF-Broadcast-QC_MacOS/`.
2. Kopiere die beiden fertigen Automator-Pakete **`ARD_ZDF_Fast_QC.workflow`** und **`ARD_ZDF_Deep_QC.workflow`** in deinen Benutzer-Services-Ordner:
   ```text
   ~/Library/Services/
   ```
   *(Tipp: Im Finder `Cmd + Shift + G` drücken, `~/Library/Services` eingeben und die beiden `.workflow`-Ordner dort hineinziehen – alternativ genügt ein Doppelklick auf die `.workflow`-Datei und ein Klick auf **„Installieren“**).*
3. Im Finder lassen sich nun eine oder mehrere `.mxf`-Dateien per **Rechtsklick → Schnellaktionen** prüfen.
4. *Hinweis beim ersten Start:* Da die Workflows aus dem Internet geladen wurden, blockiert macOS sie beim ersten Ausführen ggf. einmalig. Öffne in diesem Fall **Systemeinstellungen → Datenschutz & Sicherheit** und klicke unten bei der Meldung auf **„Dennoch öffnen“**.

### 3. Einrichtung unter Windows (Explorer → „Senden an“ oder Drag & Drop)
1. Lade das Repository herunter und entpacke den Ordner `MXF-Broadcast-QC_WindowsPowershell/` an einen beliebigen dauerhaften Ort (z. B. `C:\Tools\MXF-Broadcast-QC_WindowsPowershell\`).
2. Im Ordner befinden sich die PowerShell-Skripte (`ARD_ZDF_Fast_QC.ps1` und `ARD_ZDF_Deep_QC.ps1`) sowie die dazugehörigen Starter-Dateien (`ARD_ZDF_Fast_QC.bat` und `ARD_ZDF_Deep_QC.bat`). Alle Dateien müssen **gemeinsam im selben Ordner** bleiben – eine manuelle Pfadanpassung ist nicht nötig.
3. **Verwendung:**
   * **Per Drag & Drop:** Ziehe eine oder mehrere `.mxf`-Dateien direkt auf `ARD_ZDF_Fast_QC.bat` oder `ARD_ZDF_Deep_QC.bat`.
   * **Per Rechtsklick („Senden an“):** Drücke `Win + R`, gib `shell:sendto` ein und bestätige mit Enter. Lege in diesem Ordner Verknüpfungen zu den beiden `.bat`-Dateien ab – anschließend lassen sich `.mxf`-Dateien im Windows Explorer bequem per **Rechtsklick → Senden an** prüfen.

---

## ⚠️ Wichtiger Hinweis (Disclaimer)

Dieses Tool dient der **vorbereitenden technischen Selbstkontrolle** in der Postproduktion. Es ersetzt keine verbindliche Abnahmeprüfung durch zertifizierte Broadcast-QC-Systeme (z. B. *Cube-Tec MXF Legalizer*, *Telestream Vidchecker*, *Interra Baton*) und führt insbesondere **keinen zertifizierten PSE-Test** (Photosensitive Epilepsie nach ITU-R BT.1702) durch.
