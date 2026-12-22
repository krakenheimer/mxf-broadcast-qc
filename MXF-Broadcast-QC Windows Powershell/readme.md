# MXF Broadcast QC Scripts – Windows

Automatisierte Qualitätskontrolle (QC) für `.mxf`-Sendefiles (HD / SDR) unter **Windows** auf Basis von `FFmpeg` und `MediaInfo`.

Die Skripte dienen als schneller „Gatekeeper“-Check direkt nach dem Export aus der Postproduktion, um technische Formfehler, Pegelüberschreitungen oder Schnittfehler aufzuspüren, **bevor** das Material zur verbindlichen technischen Abnahme an die öffentlich-rechtlichen Sendeanstalten (**ARD, ZDF, ORF, ARTE**) ausgeliefert wird. Die Prüfung ist auf HD-Produktionen (`1920×1080`) im SDR-Farbraum (`ITU-R BT.709`) ausgelegt; UHD/4K- sowie HDR-Formate werden nicht berücksichtigt.

---

## 📋 Enthaltene Dateien

* **`ARD_ZDF_Fast_QC.ps1` + `ARD_ZDF_Fast_QC.bat`** – Schneller Standard-Check (Timecode, Dateiname, 8–16 Spuren, EBU R128, Phase, Schwarzbilder, Tonlöcher) mit mehrfacher Echtzeitgeschwindigkeit.
* **`ARD_ZDF_Deep_QC.ps1` + `ARD_ZDF_Deep_QC.bat`** – Erweiterter Check inklusive stichprobenartiger YCbCr-Gamut-Analyse auf jedem 5. Frame (Toleranzgrenze > 1 % nach EBU R103).

---

## 🛠️ Voraussetzungen & Installation

### 1. Abhängigkeiten installieren
Installiere **FFmpeg** (inkl. `ffprobe`) und **MediaInfo** über `winget` in der Eingabeaufforderung (`cmd`) oder PowerShell *(und starte das Terminal danach einmal neu, damit die Pfade aktiv sind)*:

```bat
winget install Gyan.FFmpeg MediaArea.MediaInfo
```

### 2. Ordner ablegen
Speichere alle vier Dateien (`*.ps1` und `*.bat`) gemeinsam in einem dauerhaften Ordner auf deinem PC, z. B. unter `C:\Tools\mxf-broadcast-qc\windows\`. 

> **Wichtig:** Die `.bat`-Starter-Dateien finden das zugehörige `.ps1`-Skript automatisch über `%~dp0` im selben Verzeichnis – daher müssen `.ps1` und `.bat` immer **gemeinsam im selben Ordner** bleiben.

---

## ▶️ Verwendung

* **Per Drag & Drop:** Ziehe eine oder mehrere `.mxf`-Dateien im Windows Explorer direkt auf `ARD_ZDF_Fast_QC.bat` oder `ARD_ZDF_Deep_QC.bat`.
* **Per Rechtsklick („Senden an“):**
  1. Drücke `Win + R`, gib `shell:sendto` ein und bestätige mit **Enter**.
  2. Lege in diesem Ordner **Verknüpfungen** (keine Kopien!) zu `ARD_ZDF_Fast_QC.bat` und `ARD_ZDF_Deep_QC.bat` ab.
  3. Klicke im Explorer mit der rechten Maustaste auf eine oder mehrere `.mxf`-Dateien und wähle **Senden an → ARD_ZDF_Fast_QC.bat** (bzw. **Deep_QC**).
* Nach Abschluss wird der Prüfbericht (`*_Fast_QC.txt` bzw. `*_Deep_QC.txt`) im selben Ordner wie die `.mxf`-Datei gespeichert und automatisch im Editor geöffnet.
