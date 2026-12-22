# MXF Broadcast QC Scripts – macOS

Automatisierte Qualitätskontrolle (QC) für `.mxf`-Sendefiles (HD / SDR) unter **macOS** auf Basis von `FFmpeg` und `MediaInfo`.

Die Skripte dienen als schneller „Gatekeeper“-Check direkt nach dem Export aus der Postproduktion, um technische Formfehler, Pegelüberschreitungen oder Schnittfehler aufzuspüren, **bevor** das Material zur verbindlichen technischen Abnahme an die öffentlich-rechtlichen Sendeanstalten (**ARD, ZDF, ORF, ARTE**) ausgeliefert wird. Die Prüfung ist auf HD-Produktionen (`1920×1080`) im SDR-Farbraum (`ITU-R BT.709`) ausgelegt; UHD/4K- sowie HDR-Formate werden nicht berücksichtigt.

---

## 📋 Enthaltene Dateien

* **`ARD_ZDF_Fast_QC.zsh`** – Schneller Standard-Check (Timecode, Dateiname, 8–16 Spuren, EBU R128, Phase, Schwarzbilder, Tonlöcher) mit mehrfacher Echtzeitgeschwindigkeit.
* **`ARD_ZDF_Deep_QC.zsh`** – Erweiterter Check inklusive stichprobenartiger YCbCr-Gamut-Analyse auf jedem 5. Frame (Toleranzgrenze > 1 % nach EBU R103).

---

## 🛠️ Voraussetzungen & Installation

### 1. Abhängigkeiten installieren
Installiere **FFmpeg** (inkl. `ffprobe`) und **MediaInfo** über [Homebrew](https://brew.sh) im Terminal *(optional zusätzlich `bmx` für `mxf2raw`)*:

```bash
brew install ffmpeg mediainfo
```

### 2. Einrichtung im Finder (Schnellaktionen)
1. Öffne **Automator** und erstelle eine neue **Schnellaktion**.
2. Stelle oben **„Arbeitsablauf empfängt aktuelle: Dateien oder Ordner“** in **„Finder“** ein.
3. Füge aus der Bibliothek links die Aktion **„Shell-Skript ausführen“** hinzu.
4. Wähle rechts oben **`Shell: /bin/zsh`** und **`Eingabe übergeben: als Argumente`**.
5. Kopiere den gesamten Inhalt von `ARD_ZDF_Fast_QC.zsh` in das Textfeld und speichere die Aktion (z. B. als `ARD ZDF Fast QC`).
6. Wiederhole die Schritte für `ARD_ZDF_Deep_QC.zsh` (z. B. als `ARD ZDF Deep QC`).

---

## ▶️ Verwendung

1. Markiere im **Finder** eine oder mehrere `.mxf`-Dateien.
2. Klicke mit der rechten Maustaste darauf und wähle **Schnellaktionen → ARD ZDF Fast QC** (bzw. **Deep QC**).
3. Nach Abschluss erscheint eine macOS-Systembenachrichtigung und der erstellte Prüfbericht (`*_Fast_QC.txt` bzw. `*_Deep_QC.txt`) öffnet sich automatisch in **TextEdit** im selben Ordner wie die Videodatei.
