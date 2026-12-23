param([Parameter(ValueFromRemainingArguments=$true)][string[]]$Files)

$Invariant = [Globalization.CultureInfo]::InvariantCulture
[Threading.Thread]::CurrentThread.CurrentCulture = $Invariant
[Threading.Thread]::CurrentThread.CurrentUICulture = $Invariant

$MissingCommands = @()
foreach ($Cmd in @("ffmpeg", "ffprobe")) {
    if (-not (Get-Command $Cmd -EA SilentlyContinue)) { $MissingCommands += $Cmd }
}
if ($MissingCommands.Count -gt 0) {
    Write-Host "Fehlende Abhängigkeit(en): $($MissingCommands -join ', ')" -ForegroundColor Red
    Write-Host "Bitte FFmpeg inkl. ffprobe installieren."
    Read-Host "Enter zum Beenden"
    exit 1
}

$CTool = if (Get-Command mxf2raw -EA SilentlyContinue) { "mxf2raw" } elseif (Get-Command mediainfo -EA SilentlyContinue) { "mediainfo" } else { $null }
if (-not $CTool) {
    Write-Host "MediaInfo oder mxf2raw fehlt!" -ForegroundColor Red
    Read-Host "Enter zum Beenden"
    exit 1
}

$RequiredFilters = @("blackdetect", "signalstats", "metadata", "lutyuv", "zscale", "geq", "ebur128", "silencedetect", "aphasemeter", "ametadata")
$Filters = (& ffmpeg -hide_banner -filters 2>$null) -join "`n"
$MissingFilters = @($RequiredFilters | Where-Object { $Filters -notmatch "\b$($_)\b" })
if ($MissingFilters.Count -gt 0) {
    Write-Host "Fehlende FFmpeg-Filter: $($MissingFilters -join ', ')" -ForegroundColor Red
    Write-Host "Für den BT.709-RGB-Check wird FFmpeg mit zscale/libzimg benötigt."
    Read-Host "Enter zum Beenden"
    exit 1
}

function To-TC([double]$s, [string]$tc) {
    if ($tc -notmatch "^\d{2}:\d{2}:\d{2}:\d{2}$") { $tc = "10:00:00:00" }
    $t = $tc -split ":"
    $start = (([int]$t[0] * 3600 + [int]$t[1] * 60 + [int]$t[2]) * 25) + [int]$t[3]
    $f = [int][math]::Round($s * 25) + $start
    $hours = [int][math]::Floor($f / 90000) % 24
    $minutes = [int][math]::Floor($f / 1500) % 60
    $seconds = [int][math]::Floor($f / 25) % 60
    $frames = $f % 25
    return "{0:D2}:{1:D2}:{2:D2}:{3:D2}" -f $hours, $minutes, $seconds, $frames
}

function Format-Check([bool]$Ok, [string]$Text) {
    if ($Ok) { return "  [ OK ] $Text" }
    return "  [FAIL] $Text"
}

function Format-Gamut([string]$State, [string]$Text) {
    if ($State -eq "OK") { return "  [ OK ] $Text" }
    if ($State -eq "WARN") { return "  [WARN] $Text" }
    return "  [FAIL] $Text"
}

function Format-Double([double]$Value) {
    return $Value.ToString("0.############", [Globalization.CultureInfo]::InvariantCulture)
}

function Get-VFilt([int]$BitDepth) {
    $scale = [math]::Pow(2, $BitDepth - 8)
    $prefMin = 5 * $scale
    $prefMax = 246 * $scale
    $totalMin = 1 * $scale
    $totalMax = 255 * $scale - 1
    $maskLegal = 16 * $scale
    $maskIllegal = 255 * $scale - 1
    $yPref = "if(lt(val,$prefMin)+gt(val,$prefMax),$maskIllegal,$maskLegal)"
    $yTotal = "if(lt(val,$totalMin)+gt(val,$totalMax),$maskIllegal,$maskLegal)"
    $rgbPrefLow = ($prefMin - 16 * $scale) / (219 * $scale)
    $rgbPrefHigh = ($prefMax - 16 * $scale) / (219 * $scale)
    $rgbTotalLow = ($totalMin - 16 * $scale) / (219 * $scale)
    $rgbTotalHigh = ($totalMax - 16 * $scale) / (219 * $scale)
    $rgbPrefExpr = "if(lt(r(X,Y),$(Format-Double $rgbPrefLow))+gt(r(X,Y),$(Format-Double $rgbPrefHigh))+lt(g(X,Y),$(Format-Double $rgbPrefLow))+gt(g(X,Y),$(Format-Double $rgbPrefHigh))+lt(b(X,Y),$(Format-Double $rgbPrefLow))+gt(b(X,Y),$(Format-Double $rgbPrefHigh)),0.996078,0.0625)"
    $rgbTotalExpr = "if(lt(r(X,Y),$(Format-Double $rgbTotalLow))+gt(r(X,Y),$(Format-Double $rgbTotalHigh))+lt(g(X,Y),$(Format-Double $rgbTotalLow))+gt(g(X,Y),$(Format-Double $rgbTotalHigh))+lt(b(X,Y),$(Format-Double $rgbTotalLow))+gt(b(X,Y),$(Format-Double $rgbTotalHigh)),0.996078,0.0625)"
    return "[0:v:0]split=2[v1][v2];[v1]blackdetect=d=0.5:pix_th=0.10[v];[v2]select='not(mod(n,5))',split=2[vy][vr];[vy]split=2[vyP][vyT];[vyP]lutyuv=y='$yPref':u='$yPref':v='$yPref',signalstats=stat=brng,metadata@YCBCR_PREF=mode=print:key=lavfi.signalstats.BRNG[vgyP];[vyT]lutyuv=y='$yTotal':u='$yTotal':v='$yTotal',signalstats=stat=brng,metadata@YCBCR_TOTAL=mode=print:key=lavfi.signalstats.BRNG[vgyT];[vr]zscale=matrixin=709:rangein=limited:matrix=709:range=full,format=gbrpf32le,split=2[vrP][vrT];[vrP]geq=r='$rgbPrefExpr':g='$rgbPrefExpr':b='$rgbPrefExpr',format=gray8,signalstats=stat=brng,metadata@RGB_PREF=mode=print:key=lavfi.signalstats.BRNG[vgrP];[vrT]geq=r='$rgbTotalExpr':g='$rgbTotalExpr':b='$rgbTotalExpr',format=gray8,signalstats=stat=brng,metadata@RGB_TOTAL=mode=print:key=lavfi.signalstats.BRNG[vgrT]"
}

function Join-NativeOutput($Items) {
    @($Items | ForEach-Object {
        if ($_ -is [System.Management.Automation.ErrorRecord] -and [string]::IsNullOrWhiteSpace($_.Exception.Message)) { "" } else { "$_" }
    }) -join "`n"
}

$AFilt = "[0:a:0][0:a:1]amerge=inputs=2,asplit=3[a1][a2][a3];[a1]ebur128=peak=true[ao1];[a2]silencedetect=n=-60dB:d=2.0[ao2];[a3]aphasemeter=video=0,ametadata@PHASE=mode=print:key=lavfi.aphasemeter.phase[ao3]"

foreach ($f in $Files) {
    if (-not (Test-Path $f) -or ([IO.Path]::GetExtension($f).ToLower() -ne ".mxf")) { continue }

    $FN = [IO.Path]::GetFileName($f)
    $Base = [IO.Path]::GetFileNameWithoutExtension($f)
    $Rep = [IO.Path]::Combine([IO.Path]::GetDirectoryName($f), $Base + "_Deep_QC.txt")
    $W = New-Object System.Collections.Generic.List[string]
    $Notes = New-Object System.Collections.Generic.List[string]
    $Status = @{ FileName = $true; ContainerVideo = $true; Timecode = $true; Audio = $true; Errors = $true; Gamut = $true }
    Write-Host "Deep-QC (HD/SDR, YCbCr & BT.709-RGB): $FN ..." -ForegroundColor Yellow

    if ($Base -cmatch "[^a-zA-Z0-9_-]") {
        $Status.FileName = $false
        $W.Add("DATEINAME: Enthält Leerzeichen, Umlaute oder Sonderzeichen (ZDF-Pflicht: nur a-z, A-Z, 0-9, -, _)")
    }

    $VInfo = Join-NativeOutput (@(& ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,profile,pix_fmt,width,height,r_frame_rate,field_order,duration:stream_tags=timecode -of default=noprint_wrappers=1 "$f" 2>&1))
    $STC = $null
    $TcLine = $VInfo -split "`n" | Where-Object { $_ -match "^TAG:timecode=" } | Select-Object -First 1
    if ($null -ne $TcLine) { $STC = ($TcLine -replace "^TAG:timecode=", "") }
    if (-not $STC) {
        $FormatTc = (& ffprobe -v error -show_entries format_tags=timecode -of default=noprint_wrappers=1:nokey=1 "$f" 2>$null | Select-Object -First 1)
        if ($null -ne $FormatTc) { $STC = $FormatTc.Trim() }
    }
    $STCDisplay = if ($STC) { $STC } else { "Fehlt" }

    $Codec = $null
    $Profile = $null
    $Wid = "0"
    $Hgt = "0"
    $FrameRate = "Unbekannt"
    $FieldOrder = "Unbekannt"
    $Dur = 999.0
    $m = [regex]::Match($VInfo, "codec_name=([^\r\n]+)")
    if ($m.Success) { $Codec = $m.Groups[1].Value.Trim() }
    $m = [regex]::Match($VInfo, "profile=([^\r\n]+)")
    if ($m.Success) { $Profile = $m.Groups[1].Value.Trim() }
    $m = [regex]::Match($VInfo, "width=(\d+)")
    if ($m.Success) { $Wid = $m.Groups[1].Value }
    $m = [regex]::Match($VInfo, "height=(\d+)")
    if ($m.Success) { $Hgt = $m.Groups[1].Value }
    $m = [regex]::Match($VInfo, "r_frame_rate=([0-9]+/[0-9]+)")
    if ($m.Success) { $FrameRate = $m.Groups[1].Value }
    $m = [regex]::Match($VInfo, "field_order=([^\r\n]+)")
    if ($m.Success) { $FieldOrder = $m.Groups[1].Value.Trim() }
    $m = [regex]::Match($VInfo, "duration=([0-9.]+)")
    if ($m.Success) { $Dur = [double]::Parse($m.Groups[1].Value, $Invariant) }

    $PixFmt = $null
    $m = [regex]::Match($VInfo, "pix_fmt=([^\r\n]+)")
    if ($m.Success) { $PixFmt = $m.Groups[1].Value.Trim() }
    $BitDepth = 8
    if ($PixFmt -and $PixFmt -match "([0-9]+)(le|be)") { $BitDepth = [int]$Matches[1] }
    $VFilter = Get-VFilt $BitDepth

    $FrameRateOk = ($FrameRate -eq "25/1")
    $FrameRateLabel = if ($FrameRateOk) { "25 fps" } else { "$FrameRate fps" }
    $CodecLabel = if ($Profile) { "$Codec ($Profile)" } else { $Codec }
    $VideoProblems = New-Object System.Collections.Generic.List[string]

    $CInfo = if ($CTool -eq "mxf2raw") { Join-NativeOutput (@(& mxf2raw -i "$f" 2>&1)) } else { Join-NativeOutput (@(& mediainfo "$f" 2>&1)) }
    $ContainerOk = ($CInfo -match "OP-?1a")
    if (-not $ContainerOk) {
        $Status.ContainerVideo = $false
        $VideoProblems.Add("Container nicht MXF OP1a")
        $W.Add("CONTAINER: Nicht MXF OP1a")
    }
    if ($Wid -ne "1920" -or $Hgt -ne "1080") {
        $Status.ContainerVideo = $false
        $VideoProblems.Add("Auflösung ${Wid}x${Hgt}")
        $W.Add("AUFLÖSUNG: ${Wid}x${Hgt} (Skript prüft nur HD/SDR 1920x1080 – kein UHD/4K)")
    }
    if (-not $FrameRateOk) {
        $Status.ContainerVideo = $false
        $VideoProblems.Add("Bildrate $FrameRate")
        $W.Add("BILDRATE: $FrameRate (Pflicht: 25 fps)")
    }
    if (-not $Codec) {
        $Status.ContainerVideo = $false
        $VideoProblems.Add("Codec nicht ermittelbar")
        $W.Add("CODEC: Codec nicht ermittelbar")
    }
    if ($FrameRateOk -and $FieldOrder -eq "progressive") {
        $Notes.Add("HINWEIS 1080p/25: ZDF OK; ARD nur nach Absprache")
    }

    if ($STC -ne "10:00:00:00") {
        $Status.Timecode = $false
        $W.Add("TIMECODE: Start-TC ist '$STCDisplay' (ARD/ZDF Soll: 10:00:00:00)")
    }

    $AInfo = @(& ffprobe -v error -select_streams a -show_entries stream=sample_rate,channels -of csv=p=0 "$f" 2>&1 | Where-Object { $_ -match "^\d+,\d+$" })
    $ACnt = $AInfo.Count
    $RateValues = @($AInfo | ForEach-Object { ($_ -split ",")[0] })
    $ChannelValues = @($AInfo | ForEach-Object { [int]($_ -split ",")[1] })
    $UniqueRates = @($RateValues | Select-Object -Unique)
    $UniqueChannels = @($ChannelValues | Select-Object -Unique)
    $SR = if ($UniqueRates.Count -eq 1) { $UniqueRates[0] } elseif ($UniqueRates.Count -gt 1) { $UniqueRates -join "/" } else { "0" }
    $FCh = if ($UniqueChannels.Count -eq 1) { $UniqueChannels[0] } else { 0 }
    $AudioProblems = New-Object System.Collections.Generic.List[string]

    if ($SR -ne "48000") {
        $Status.Audio = $false
        $AudioProblems.Add("Abtastrate $SR Hz")
        $W.Add("AUDIO-TAKT: $SR Hz (Pflicht: 48000 Hz)")
    }
    if ($FCh -ne 1) {
        $Status.Audio = $false
        $AudioProblems.Add("nicht diskret mono")
        $W.Add("AUDIO-LAYOUT: Nicht diskret mono (CHCOUNT=1 Pflicht)")
    }
    if ($ACnt -lt 8 -or $ACnt -gt 16 -or ($ACnt % 2) -ne 0) {
        $Status.Audio = $false
        $AudioProblems.Add("$ACnt Audiospuren")
        $W.Add("AUDIO-SPUREN: $ACnt Spuren (Pflicht: mindestens 8, max. 16 geradzahlig)")
    }

    $AudioAnalysis = ($ACnt -ge 2 -and $FCh -eq 1)
    if ($AudioAnalysis) {
        $Log = Join-NativeOutput (@(& ffmpeg -hide_banner -nostats -i "$f" -filter_complex "$VFilter;$AFilt" -map "[v]" -map "[vgyP]" -map "[vgyT]" -map "[vgrP]" -map "[vgrT]" -map "[ao1]" -map "[ao2]" -map "[ao3]" -f null - 2>&1))
    } else {
        $Log = Join-NativeOutput (@(& ffmpeg -hide_banner -nostats -i "$f" -filter_complex "$VFilter" -map "[v]" -map "[vgyP]" -map "[vgyT]" -map "[vgrP]" -map "[vgrT]" -f null - 2>&1))
    }
    $ExitCode = $LASTEXITCODE

    $I = $null
    $Peak = $null
    $Lra = $null
    $MaxSt = $null
    $AvgPh = $null
    $Ebu = $null

    if ($ExitCode -ne 0) {
        $Status.Audio = $false
        $Status.Errors = $false
        $Status.Gamut = $false
        $AudioProblems.Add("FFmpeg-Analyse fehlgeschlagen")
        $W.Add("ANALYSE: FFmpeg-Fehler (Exit-Code $ExitCode); Fehlerlog im Report")
    } else {
        $m = [regex]::Match($Log, "Summary:([\s\S]*)")
        if ($m.Success) { $Ebu = $m.Groups[1].Value }

        if ($AudioAnalysis) {
            if ($null -eq $Ebu) {
                $Status.Audio = $false
                $AudioProblems.Add("EBU R128 nicht messbar")
                $W.Add("EBU R128: Keine Zusammenfassung im FFmpeg-Log")
            } else {
                $m = [regex]::Match($Ebu, "I:\s+(-?[0-9.]+)\s+LUFS")
                if ($m.Success) { $I = [double]::Parse($m.Groups[1].Value, $Invariant) }
                $m = [regex]::Match($Ebu, "Peak:\s+(-?[0-9.]+)\s+dBFS")
                if ($m.Success) { $Peak = [double]::Parse($m.Groups[1].Value, $Invariant) }
                $m = [regex]::Match($Ebu, "LRA:\s+([0-9.]+)\s+LU")
                if ($m.Success) { $Lra = [double]::Parse($m.Groups[1].Value, $Invariant) }

                if ($null -eq $I) {
                    $Status.Audio = $false
                    $AudioProblems.Add("Lautheit nicht messbar")
                    $W.Add("LAUTHEIT: Kein Integrated-Loudness-Wert im EBU-R128-Summary")
                } elseif ($I -lt -23.5 -or $I -gt -22.5) {
                    $Status.Audio = $false
                    $AudioProblems.Add("Lautheit $($I.ToString('F1', $Invariant)) LUFS")
                    $W.Add("LAUTHEIT: $($I.ToString('F1', $Invariant)) LUFS (Soll: -23.0 ±0.5)")
                }
                if ($null -eq $Peak) {
                    $Status.Audio = $false
                    $AudioProblems.Add("True Peak nicht messbar")
                    $W.Add("TRUE PEAK: Kein True-Peak-Wert im EBU-R128-Summary")
                } elseif ($Peak -gt -1.0) {
                    $Status.Audio = $false
                    $AudioProblems.Add("True Peak $($Peak.ToString('F1', $Invariant)) dBTP")
                    $W.Add("TRUE PEAK: $($Peak.ToString('F1', $Invariant)) dBTP (Max: -1.0)")
                }
                if ($null -eq $Lra) {
                    $Status.Audio = $false
                    $AudioProblems.Add("LRA nicht messbar")
                    $W.Add("DYNAMIK (LRA): Kein LRA-Wert im EBU-R128-Summary")
                } elseif ($Lra -gt 20.0) {
                    $Status.Audio = $false
                    $AudioProblems.Add("LRA $($Lra.ToString('F1', $Invariant)) LU")
                    $W.Add("DYNAMIK (LRA): $($Lra.ToString('F1', $Invariant)) LU (Max: 20.0)")
                }
            }

            $StVals = @([regex]::Matches($Log, "S:\s*(-?[0-9.]+)") | ForEach-Object { [double]::Parse($_.Groups[1].Value, $Invariant) })
            if ($StVals.Count -gt 0 -and $Dur -lt 30.0) {
                $MaxSt = ($StVals | Measure-Object -Maximum).Maximum
                if ($MaxSt -gt -18.0) {
                    $Status.Audio = $false
                    $AudioProblems.Add("Short-Term $($MaxSt.ToString('F1', $Invariant)) LUFS")
                    $W.Add("SHORT-FORM (<30s): Max ST $($MaxSt.ToString('F1', $Invariant)) LUFS (Max: -18.0)")
                }
            }

            $PhVals = @([regex]::Matches($Log, "lavfi\.aphasemeter\.phase=(-?[0-9.]+)") | ForEach-Object { [double]::Parse($_.Groups[1].Value, $Invariant) })
            if ($PhVals.Count -gt 0) {
                $AvgPh = [math]::Round(($PhVals | Measure-Object -Average).Average, 2)
                if ($AvgPh -lt 0) {
                    $Status.Audio = $false
                    $AudioProblems.Add("Korrelation $($AvgPh.ToString('F2', $Invariant))")
                    $W.Add("PHASENFEHLER: Korrelation $($AvgPh.ToString('F2', $Invariant)) (< 0)")
                }
            } else {
                $Status.Audio = $false
                $AudioProblems.Add("Korrelation nicht messbar")
                $W.Add("PHASENFEHLER: Keine Korrelationswerte im FFmpeg-Log")
            }
        }
    }

    $IText = if ($null -ne $I) { $I.ToString("F1", $Invariant) } else { "n/a" }
    $PeakText = if ($null -ne $Peak) { $Peak.ToString("F1", $Invariant) } else { "n/a" }
    $LraText = if ($null -ne $Lra) { $Lra.ToString("F1", $Invariant) } else { "n/a" }
    $MaxStText = if ($null -ne $MaxSt) { $MaxSt.ToString("F1", $Invariant) } else { "n/a" }
    $PhText = if ($null -ne $AvgPh) { $AvgPh.ToString("F2", $Invariant) } else { "n/a" }
    $EbuDisplay = if ($null -ne $Ebu) { $Ebu } else { "Keine EBU-R128-Zusammenfassung verfügbar." }

    $Blk = @()
    foreach ($m in [regex]::Matches($Log, "black_start:\s*([0-9.]+)\s+black_end:\s*([0-9.]+)\s+black_duration:\s*([0-9.]+)")) {
        $tcIn = To-TC $m.Groups[1].Value $STC
        $tcOut = To-TC $m.Groups[2].Value $STC
        $Blk += "  TC In: $tcIn | TC Out: $tcOut | Dauer: $($m.Groups[3].Value)s"
    }
    if ($Blk.Count -gt 0) {
        $Status.Errors = $false
        $W.Add("SCHWARZBILDER gefunden (Abschnitt 3)")
    }

    $Sil = @()
    $sTmp = $null
    foreach ($l in ($Log -split "`n")) {
        $m = [regex]::Match($l, "silence_start:\s*([0-9.]+)")
        if ($m.Success) { $sTmp = $m.Groups[1].Value; continue }
        $m = [regex]::Match($l, "silence_end:\s*([0-9.]+).*silence_duration:\s*([0-9.]+)")
        if ($m.Success -and $null -ne $sTmp) {
            $tcIn = To-TC $sTmp $STC
            $tcOut = To-TC $m.Groups[1].Value $STC
            $Sil += "  TC In: $tcIn | TC Out: $tcOut | Dauer: $($m.Groups[2].Value)s"
            $sTmp = $null
        }
    }
    if ($Sil.Count -gt 0) {
        $Status.Errors = $false
        $W.Add("TONLÖCHER gefunden (Abschnitt 4)")
    }

    $GamutPref = @()
    $GamutTotal = @()
    $ptsYP = 0.0
    $ptsYT = 0.0
    $ptsRP = 0.0
    $ptsRT = 0.0
    $ycP = 0
    $ycT = 0
    $rcP = 0
    $rcT = 0
    foreach ($l in ($Log -split "`n")) {
        $m = [regex]::Match($l, "metadata@YCBCR_PREF.*pts_time:([0-9.]+)")
        if ($m.Success) { $ptsYP = [double]::Parse($m.Groups[1].Value, $Invariant); continue }
        $m = [regex]::Match($l, "metadata@YCBCR_PREF.*lavfi\.signalstats\.BRNG=(-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)")
        if ($m.Success) {
            $brng = [double]::Parse($m.Groups[1].Value, $Invariant)
            if ($brng -gt 0.01 -and $ycP -lt 20) {
                $tc = To-TC $ptsYP $STC
                $pct = [math]::Round($brng * 100, 1)
                $GamutPref += "  [YCbCr pref] TC: $tc | Pixel außerhalb bevorzugter Grenzen: $pct%"
                $ycP++
            }
            continue
        }
        $m = [regex]::Match($l, "metadata@YCBCR_TOTAL.*pts_time:([0-9.]+)")
        if ($m.Success) { $ptsYT = [double]::Parse($m.Groups[1].Value, $Invariant); continue }
        $m = [regex]::Match($l, "metadata@YCBCR_TOTAL.*lavfi\.signalstats\.BRNG=(-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)")
        if ($m.Success) {
            $brng = [double]::Parse($m.Groups[1].Value, $Invariant)
            if ($brng -gt 0.01 -and $ycT -lt 20) {
                $tc = To-TC $ptsYT $STC
                $pct = [math]::Round($brng * 100, 1)
                $GamutTotal += "  [YCbCr total] TC: $tc | Pixel außerhalb Gesamtbereich: $pct%"
                $ycT++
            }
            continue
        }
        $m = [regex]::Match($l, "metadata@RGB_PREF.*pts_time:([0-9.]+)")
        if ($m.Success) { $ptsRP = [double]::Parse($m.Groups[1].Value, $Invariant); continue }
        $m = [regex]::Match($l, "metadata@RGB_PREF.*lavfi\.signalstats\.BRNG=(-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)")
        if ($m.Success) {
            $brng = [double]::Parse($m.Groups[1].Value, $Invariant)
            if ($brng -gt 0.01 -and $rcP -lt 20) {
                $tc = To-TC $ptsRP $STC
                $pct = [math]::Round($brng * 100, 1)
                $GamutPref += "  [RGB pref]   TC: $tc | Pixel außerhalb bevorzugter Grenzen: $pct%"
                $rcP++
            }
            continue
        }
        $m = [regex]::Match($l, "metadata@RGB_TOTAL.*pts_time:([0-9.]+)")
        if ($m.Success) { $ptsRT = [double]::Parse($m.Groups[1].Value, $Invariant); continue }
        $m = [regex]::Match($l, "metadata@RGB_TOTAL.*lavfi\.signalstats\.BRNG=(-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)")
        if ($m.Success) {
            $brng = [double]::Parse($m.Groups[1].Value, $Invariant)
            if ($brng -gt 0.01 -and $rcT -lt 20) {
                $tc = To-TC $ptsRT $STC
                $pct = [math]::Round($brng * 100, 1)
                $GamutTotal += "  [RGB total]  TC: $tc | Pixel außerhalb Gesamtbereich: $pct%"
                $rcT++
            }
        }
    }
    $GamutState = "OK"
    if ($GamutTotal.Count -gt 0) { $GamutState = "FAIL" }
    elseif ($GamutPref.Count -gt 0) { $GamutState = "WARN" }
    if ($ExitCode -ne 0) { $GamutState = "FAIL" }
    $Status.Gamut = ($GamutState -ne "FAIL")
    if ($GamutState -eq "FAIL" -and $ExitCode -eq 0) {
        $W.Add("GAMUT / PEGEL: Pixel außerhalb des Gesamt-Videosignalbereichs gefunden (Abschnitt 5)")
    } elseif ($GamutState -eq "WARN") {
        $Notes.Add("GAMUT / PEGEL: Bevorzugte Grenzen überschritten (Abschnitt 5)")
    }
    $Gamut = @($GamutPref + $GamutTotal)
    if ($Gamut.Count -gt 0) {
        $Gamut += ""
        $Gamut += "  [i] HINWEIS ZU GAMUT / LEGAL RANGE:"
        $Gamut += "      Nominalbereich und zulässige Toleranz sind zu unterscheiden."
        $Gamut += "      Bevorzugte Grenzen sind Hinweise; der Gesamt-Videosignalbereich ist eine harte Grenze."
        $Gamut += "      Broadcaster-spezifische Vorgaben haben Vorrang."
    }

    $FailCount = 0
    foreach ($Key in @("FileName", "ContainerVideo", "Timecode", "Audio", "Errors", "Gamut")) {
        if (-not ($Status[$Key])) { $FailCount++ }
    }
    $PunktText = if ($FailCount -eq 1) { "Punkt" } else { "Punkte" }
    $Header = if ($FailCount -eq 0 -and $GamutState -eq "OK") { "QC-ERGEBNIS:  [ OK ] KEINE ABWEICHUNGEN GEFUNDEN" } elseif ($FailCount -eq 0) { "QC-ERGEBNIS:  [ i ] KEINE FEHLER, ABER HINWEISE VORHANDEN" } else { "QC-ERGEBNIS:  [ X ] FEHLER / ABWEICHUNGEN GEFUNDEN ($FailCount $PunktText prüfen)" }

    $FileNameText = if ($Status.FileName) { "Dateiname (keine Leerzeichen/Sonderzeichen)" } else { "Dateiname: unerlaubte Zeichen (nur a-z, A-Z, 0-9, -, _)" }
    $ContainerVideoText = if ($Status.ContainerVideo) { "Container & Video (MXF OP1a, ${Wid}x${Hgt}, $FrameRateLabel, $CodecLabel)" } else { "Container & Video: $($VideoProblems -join '; ')" }
    $TimecodeText = if ($Status.Timecode) { "Start-Timecode: 10:00:00:00" } else { "Start-Timecode: '$STCDisplay' -> Soll: 10:00:00:00" }
    $AudioText = if ($Status.Audio) { "Audio-Layout & Lautheit ($ACnt Tracks, $IText LUFS, $PeakText dBTP, Korrelation: $PhText)" } else { "Audio-Layout & Lautheit: $($AudioProblems -join '; ')" }
    $ErrorsText = if ($Status.Errors) { "Schwarzbilder & Tonlöcher (keine Auffälligkeiten)" } elseif ($ExitCode -ne 0) { "Schwarzbilder & Tonlöcher: Prüfung unvollständig" } else { "Schwarzbilder & Tonlöcher: Auffälligkeiten (Abschnitte 3/4)" }
    $GamutText = if ($ExitCode -ne 0) { "Gamut / Legal Range: Prüfung unvollständig" } elseif ($GamutState -eq "OK") { "Gamut / Legal Range (keine Überschreitung)" } elseif ($GamutState -eq "WARN") { "Gamut / Legal Range: Bevorzugte Grenzen überschritten (siehe Abschnitt 5)" } else { "Gamut / Legal Range: Außerhalb des Gesamt-Videosignalbereichs (siehe Abschnitt 5)" }

    $Report = @(
        "################################################################################"
        ""
        $Header
        ""
        "################################################################################"
        ""
        "Datei:   $FN"
        ""
        "Prüfung: ARD / ZDF / ORF / ARTE Deep-QC (HD/SDR, inkl. YCbCr & BT.709-RGB)"
        ""
        "Datum:   $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"
        ""
        ""
        "ZUSAMMENFASSUNG DER PRÜFPUNKTE:"
        ""
        (Format-Check $Status.FileName $FileNameText)
        ""
        (Format-Check $Status.ContainerVideo $ContainerVideoText)
        ""
        (Format-Check $Status.Timecode $TimecodeText)
        ""
        (Format-Check $Status.Audio $AudioText)
        ""
        (Format-Check $Status.Errors $ErrorsText)
        ""
        (Format-Gamut $GamutState $GamutText)
        ""
        "--------------------------------------------------------------------------------"
        ""
        "DETAILS ZU DEN ABWEICHUNGEN:"
        ""
        if ($W.Count -eq 0) { "  -> Keine." } else { $W | ForEach-Object { "  -> $_" } }
        if ($Notes.Count -gt 0) {
            ""
            "HINWEISE:"
            $Notes | ForEach-Object { "  -> $_" }
        }
        ""
        "################################################################################"
        ""
        ""
        "=== 1. VIDEO & TIMECODE (Start-TC: $STCDisplay) ==="
        ""
        $VInfo
        ""
        "=== 2. AUDIO (Spuren 1+2 = Sendeton; $ACnt Tracks, $SR Hz) & EBU R128 ==="
        ""
        "Integrated Loudness: $IText LUFS"
        "Maximum True Peak: $PeakText dBTP"
        "Loudness Range: $LraText LU"
        "Max Short-Term: $MaxStText LUFS"
        "Korrelation (Spur 1/2): $PhText"
        ""
        "Audio-Streams (ffprobe):"
        if ($AInfo.Count -eq 0) { "Keine Audio-Streams." } else { $AInfo }
        ""
        "Summary:$EbuDisplay"
        ""
        "=== 3. SCHWARZBILDER (>= 0.5s) ==="
        ""
        if ($Blk.Count -eq 0) { "Keine gefunden." } else { $Blk }
        ""
        "=== 4. TONLÖCHER (>= 2.0s unter -60 dBFS) ==="
        ""
        if ($Sil.Count -eq 0) { "Keine gefunden." } else { $Sil }
        ""
        "=== 5. GAMUT / LEGAL RANGE CHECK (YCbCr & BT.709-RGB, Jeder 5. Frame, > 1% Fläche) ==="
        ""
        if ($ExitCode -ne 0) { "Analyse unvollständig (FFmpeg-Fehler)." } elseif ($GamutState -eq "OK") { "Keine Gamut-Überschreitungen gefunden." } else { $Gamut }
        ""
        "=== 6. MXF-CONTAINER ($($CTool.ToUpper())) ==="
        ""
        $CInfo
        if ($ExitCode -ne 0) {
            ""
            "=== 7. FFMPEG-FEHLERLOG (letzte 50 Zeilen) ==="
            ""
            $Log -split "`n" | Select-Object -Last 50
        }
    )
    $Report | Out-File -FilePath $Rep -Encoding UTF8
    Start-Process notepad.exe "`"$Rep`""
}
