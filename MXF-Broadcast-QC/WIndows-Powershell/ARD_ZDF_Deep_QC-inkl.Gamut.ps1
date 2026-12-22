param([Parameter(ValueFromRemainingArguments=$true)][string[]]$Files)
if (-not (Get-Command ffmpeg -EA SilentlyContinue)) { Write-Host "ffmpeg fehlt!"; pause; exit 1 }
$CTool = if (Get-Command mxf2raw -EA SilentlyContinue) { "mxf2raw" } else { "mediainfo" }

function To-TC([double]$s, [string]$tc) {
    if ($tc -notmatch "^\d{2}:\d{2}:\d{2}:\d{2}$") { $tc = "10:00:00:00" }
    $t = $tc -split ":"; $f = [math]::Round($s*25) + ([int]$t[0]*3600+[int]$t[1]*60+[int]$t[2])*25 + [int]$t[3]
    "{0:D2}:{1:D2}:{2:D2}:{3:D2}" -f ([math]::Floor($f/90000)%24), ([math]::Floor($f/1500)%60), ([math]::Floor($f/25)%60), ($f%25)
}

foreach ($f in $Files) {
    if (-not (Test-Path $f) -or ([IO.Path]::GetExtension($f).ToLower() -ne ".mxf")) { continue }
    $Rep = [IO.Path]::ChangeExtension($f, $null) + "_Deep_QC.txt"; $FN = [IO.Path]::GetFileName($f); $Base = [IO.Path]::GetFileNameWithoutExtension($f)
    $W = New-Object System.Collections.Generic.List[string]
    Write-Host "Deep-QC (HD/SDR, inkl. Gamut): $FN ..." -ForegroundColor Yellow

    if ($Base -cmatch "[^a-zA-Z0-9_-]") { $W.Add("  [!] DATEINAME: Enthält Leerzeichen, Umlaute oder Sonderzeichen (ZDF-Pflicht: nur a-z, A-Z, 0-9, -, _)") }

    $VInfo = (& ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,pix_fmt,width,height,r_frame_rate,field_order,duration:stream_tags=timecode -of default=noprint_wrappers=1 "$f" 2>&1) -join "`n"
    $STC = ($VInfo -split "`n" | Where-Object { $_ -match "^TAG:timecode=" } | Select-Object -First 1) -replace "^TAG:timecode=", ""
    if (-not $STC) { $STC = (& ffprobe -v error -show_entries format_tags=timecode -of default=noprint_wrappers=1:nokey=1 "$f" 2>&1 | Select-Object -First 1).Trim() }
    $Dur = if ($VInfo -match "duration=([0-9.]+)") { [double]$Matches[1] } else { 999 }
    $Wid = if ($VInfo -match "width=(\d+)") { $Matches[1] } else { "0" }
    $Hgt = if ($VInfo -match "height=(\d+)") { $Matches[1] } else { "0" }

    if ($Wid -ne "1920" -or $Hgt -ne "1080") { $W.Add("  [!] AUFLÖSUNG: ${Wid}x${Hgt} (Skript prüft nur HD/SDR 1920x1080 – kein UHD/4K)") }
    if ($STC -ne "10:00:00:00") { $W.Add("  [!] TIMECODE: Start-TC ist '$(if($STC){$STC}else{'Fehlt'})' (ARD/ZDF Soll: 10:00:00:00)") }
    if ($VInfo -match "r_frame_rate=25/1" -and $VInfo -match "field_order=progressive") { $W.Add("  [i] HINWEIS 1080p/25: ZDF OK; ARD nur nach Absprache") }

    $AInfo = @(& ffprobe -v error -select_streams a -show_entries stream=channels,sample_rate -of csv=p=0 "$f" 2>&1 | Where-Object { $_ -match "^\d+,\d+$" })
    $ACnt = $AInfo.Count; $SR = if ($ACnt -gt 0) { ($AInfo[0] -split ",")[0] } else { "0" }; $FCh = if ($ACnt -gt 0) { [int]($AInfo[0] -split ",")[1] } else { 0 }
    if ($SR -ne "48000") { $W.Add("  [!] AUDIO-TAKT: $SR Hz (Pflicht: 48000 Hz)") }
    if ($FCh -ne 1) { $W.Add("  [!] AUDIO-LAYOUT: Nicht diskret mono (CHCOUNT=1 Pflicht)") }
    elseif ($ACnt -lt 8 -or $ACnt -gt 16 -or ($ACnt % 2) -ne 0) { $W.Add("  [!] AUDIO-SPUREN: Nur $ACnt Spuren (Pflicht: mindestens 8, max. 16 geradzahlig)") }

    $VFilt = "[0:v:0]split=2[v1][v2];[v1]blackdetect=d=0.5:pix_th=0.10[v];[v2]select='not(mod(n\,5))',signalstats=stat=brng,metadata=mode=print[vg]"
    if ($ACnt -ge 2 -and $FCh -eq 1) {
        $Log = (& ffmpeg -nostats -i "$f" -filter_complex "$VFilt;[0:a:0][0:a:1]amerge=inputs=2,asplit=3[a1][a2][a3];[a1]ebur128=peak=true[ao1];[a2]silencedetect=n=-60dB:d=2.0[ao2];[a3]aphasemeter=video=0[ao3]" -map "[v]" -map "[vg]" -map "[ao1]" -map "[ao2]" -map "[ao3]" -f null - 2>&1) -join "`n"
    } else {
        $Log = (& ffmpeg -nostats -i "$f" -filter_complex "$VFilt" -map "[v]" -map "[vg]" -f null - 2>&1) -join "`n"
    }

    $Ebu = ($Log -split "Summary:")[1]
    if ($Ebu -match "I:\s+(-?[0-9.]+)\s+LUFS" -and ([double]$Matches[1] -lt -23.5 -or [double]$Matches[1] -gt -22.5)) { $W.Add("  [!] LAUTHEIT: $($Matches[1]) LUFS (Soll: -23.0 ±0.5)") }
    if ($Ebu -match "Peak:\s+(-?[0-9.]+)\s+dBFS" -and ([double]$Matches[1] -gt -1.0)) { $W.Add("  [!] TRUE PEAK: $($Matches[1]) dBTP (Max: -1.0)") }
    if ($Ebu -match "LRA:\s+([0-9.]+)\s+LU" -and ([double]$Matches[1] -gt 20.0)) { $W.Add("  [!] DYNAMIK (LRA): $($Matches[1]) LU (Max: 20.0)") }

    $StVals = [regex]::Matches($Log, "S:\s*(-?[0-9.]+)") | ForEach-Object { [double]$_.Groups[1].Value }
    if ($StVals.Count -gt 0 -and $Dur -lt 30.0) {
        $MaxSt = ($StVals | Measure-Object -Maximum).Maximum
        if ($MaxSt -gt -18.0) { $W.Add("  [!] SHORT-FORM (<30s): Max ST $MaxSt LUFS (Max: -18.0)") }
    }
    $PhVals = [regex]::Matches($Log, "lavfi\.aphasemeter\.phase=(-?[0-9.]+)") | ForEach-Object { [double]$_.Groups[1].Value }
    $AvgPh = if ($PhVals.Count -gt 0) { [math]::Round(($PhVals | Measure-Object -Average).Average, 2) } else { $null }
    if ($null -ne $AvgPh -and $AvgPh -lt 0) { $W.Add("  [!] PHASENFEHLER: Korrelation $AvgPh (< 0)") }

    $Gamut = @(); $pts = 0.0
    foreach ($l in ($Log -split "`n")) {
        if ($l -match "pts_time:([0-9.]+)") { $pts = [double]$Matches[1] }
        elseif ($l -match "lavfi\.signalstats\.BRNG=([0-9.]+)" -and [double]$Matches[1] -gt 0.01 -and $Gamut.Count -lt 30) {
            $Gamut += "  TC: $(To-TC $pts $STC) | Illegale Pixel: $([math]::Round([double]$Matches[1]*100, 1))%"
        }
    }
    if ($Gamut.Count -gt 0) { $W.Add("  [!] GAMUT / PEGEL: Illegale Video-Pegel > 1% gefunden (Abschnitt 5)") }

    $Blk = @(); foreach ($m in [regex]::Matches($Log, "black_start:([0-9.]+)\s+black_end:([0-9.]+)\s+black_duration:([0-9.]+)")) {
        $Blk += "  TC In: $(To-TC $m.Groups[1].Value $STC) | TC Out: $(To-TC $m.Groups[2].Value $STC) | Dauer: $($m.Groups[3].Value)s"
    }
    if ($Blk.Count -gt 0) { $W.Add("  [!] SCHWARZBILDER gefunden (Abschnitt 3)") }

    $Sil = @(); $sTmp = $null
    foreach ($l in ($Log -split "`n")) {
        if ($l -match "silence_start:([0-9.]+)") { $sTmp = $Matches[1] }
        elseif ($l -match "silence_end:([0-9.]+).*silence_duration:([0-9.]+)" -and $null -ne $sTmp) {
            $Sil += "  TC In: $(To-TC $sTmp $STC) | TC Out: $(To-TC $Matches[1] $STC) | Dauer: $($Matches[2])s"; $sTmp = $null
        }
    }
    if ($Sil.Count -gt 0) { $W.Add("  [!] TONLÖCHER gefunden (Abschnitt 4)") }

    $CInfo = if ($CTool -eq "mxf2raw") { (& mxf2raw -i "$f" 2>&1) -join "`n" } else { (& mediainfo "$f" 2>&1) -join "`n" }
    if ($CInfo -notmatch "OP-?1a") { $W.Add("  [!] CONTAINER: Nicht MXF OP1a") }

    @(
        "ARD/ZDF DEEP-QC REPORT (HD/SDR, INKL. GAMUT): $FN ($(Get-Date -Format 'dd.MM.yyyy HH:mm:ss'))`n=================================================================="
        if ($W.Count -eq 0) { "STATUS: [OK] ALLE GEPRÜFTEN VORGABEN EINGEHALTEN" } else { "STATUS: [ACHTUNG] ABWEICHUNGEN:"; $W }
        "=================================================================="
        "`n=== 1. VIDEO & TIMECODE (Start-TC: $(if($STC){$STC}else{'Fehlt'})) ===`n$VInfo"
        "`n=== 2. AUDIO ($ACnt Tracks, Korrelation: $AvgPh) & EBU R128 ===`nSummary:$Ebu"
        "`n=== 3. SCHWARZBILDER (>= 0.5s) ==="; if ($Blk.Count -eq 0) { "Keine gefunden." } else { $Blk }
        "`n=== 4. TONLÖCHER (>= 2.0s unter -60 dBFS) ==="; if ($Sil.Count -eq 0) { "Keine gefunden." } else { $Sil }
        "`n=== 5. GAMUT / LEGAL RANGE CHECK (Jeder 5. Frame, > 1% Fläche) ==="; if ($Gamut.Count -eq 0) { "Keine Gamut-Überschreitungen gefunden." } else { $Gamut }
        "`n=== 6. MXF-CONTAINER ($($CTool.ToUpper())) ===`n$CInfo"
    ) | Out-File -FilePath $Rep -Encoding UTF8
    Start-Process notepad.exe "`"$Rep`""
}
