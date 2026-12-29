# ============================================================
# VERIFICA VIRUSTOTAL / PIPELINE TRIAGE MULTI-LIVELLO
# ------------------------------------------------------------
# Script separato da stato-sistema.ps1 (che non fa chiamate di
# rete): va lanciato solo da chi vuole il controllo online,
# tramite il pulsante "Verifica file sospetti" o da console.
#
# Implementa una pipeline "a imbuto" per ridurre le chiamate
# verso VirusTotal ed evitare errori HTTP 429:
#   1) Calcolo hash SHA-256 locale e deduplica
#   2) Cache locale persistente (scadenza configurabile, 7 gg)
#   3) Filtro di fiducia locale (firma digitale Authenticode)
#   4) Lookup hash in cascata (SOLO hash, mai upload del file):
#        a) MalwareBazaar (abuse.ch)
#        b) MetaDefender Cloud (OPSWAT)
#   5) Coda rate-limited su VirusTotal (fallback finale, >= 16s)
#   6) Riepilogo leggibile e aggiornamento opzionale di
#      whitelist.txt solo dopo conferma esplicita dell'utente.
#
# Ogni provider viene saltato automaticamente se la relativa
# chiave API e' mancante o vuota. Nessuna chiave viene mai
# scritta nel codice ne' stampata nei log.
# ============================================================

param(
    [string]$Report = "",
    [string]$ApiKey = "",
    [string]$MalwareBazaarApiKey = "",
    [string]$MetaDefenderApiKey = "",
    [int]$RichiesteAlMinuto = 4,
    [int]$PausaVirusTotalSecondi = 16,
    [int]$LimiteGiornaliero = 500,
    [int]$TentativiMax = 5,
    [int]$AttesaMassimaSecondi = 120,
    [int]$CacheGiorniValidita = 7,
    [switch]$IncludiGiaPresenti,
    [switch]$NoPrompt,
    [string]$WhitelistFile = ""
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

# PowerShell 5.1: forza TLS 1.2 per tutte le chiamate HTTPS
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {}

# ============================================================
# BLOCCO DI CONFIGURAZIONE UNICO
# (percorsi, cache, provider API, vendor fidati)
# ============================================================

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$photoDir = Join-Path $scriptDir "fotografie"

$Config = @{
    WhitelistPath          = if ([string]::IsNullOrWhiteSpace($WhitelistFile)) { Join-Path $scriptDir "whitelist.txt" } else { $WhitelistFile }
    CachePath              = Join-Path $photoDir "virustotal-cache.json"
    CacheGiorniValidita    = [Math]::Max(1, $CacheGiorniValidita)
    PausaMinimaVTSecondi   = [Math]::Max(16, [Math]::Max($PausaVirusTotalSecondi, [int][Math]::Ceiling(60 / [Math]::Max(1, $RichiesteAlMinuto))))

    # File chiave API nella cartella del progetto (in ordine di priorita')
    MalwareBazaarKeyFiles  = @("abusech MalwareBazaar api.txt", "chiave-malwarebazaar.txt", "malwarebazaar-api-key.txt")
    MetaDefenderKeyFiles   = @("OPSWAT MetaDefender api.txt", "chiave-metadefender.txt", "metadefender-api-key.txt")
    VirusTotalKeyFiles     = @("chiave-virustotal.txt", "vt api.txt", "vt-api-key.txt")

    # Variabili d'ambiente di fallback
    MalwareBazaarEnvVar    = "MALWAREBAZAAR_API_KEY"
    MetaDefenderEnvVar     = "METADEFENDER_API_KEY"
    VirusTotalEnvVar       = "VT_API_KEY"

    # Endpoint API (solo lookup per hash SHA-256)
    MalwareBazaarUrl       = "https://mb-api.abuse.ch/api/v1/"
    MetaDefenderUrlBase    = "https://api.metadefender.com/v4/hash/"
    VirusTotalUrlBase      = "https://www.virustotal.com/api/v3/files/"

    # Vendor affidabili per il filtro locale Authenticode (firma Valid)
    VendorAffidabili       = @(
        "Microsoft Corporation",
        "Microsoft Windows",
        "Google LLC",
        "NVIDIA Corporation",
        "Intel Corporation",
        "Advanced Micro Devices",
        "AMD",
        "Apple Inc.",
        "Adobe Inc.",
        "Adobe Systems",
        "Mozilla Corporation",
        "Valve Corp.",
        "Valve Corporation",
        "Discord Inc.",
        "Spotify AB",
        "Dell Inc.",
        "HP Inc.",
        "Hewlett-Packard",
        "Lenovo",
        "Realtek Semiconductor",
        "Logitech",
        "ASUSTeK",
        "Acer Incorporated",
        "Dropbox, Inc.",
        "Zoom Video Communications",
        "GitHub, Inc.",
        "Oracle America",
        "Brave Software",
        "Cloudflare, Inc.",
        "1Password"
    )
}

# ============================================================
# 1. Trova il report da usare
# ============================================================

$targetFile = $null
if (-not [string]::IsNullOrWhiteSpace($Report)) {
    if (Test-Path -LiteralPath $Report) { $targetFile = Get-Item -LiteralPath $Report }
    elseif (Test-Path -LiteralPath (Join-Path $photoDir $Report)) { $targetFile = Get-Item -LiteralPath (Join-Path $photoDir $Report) }
}

if (-not $targetFile) {
    $files = @(Get-ChildItem -LiteralPath $photoDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($files.Count -eq 0) {
        Write-Host "Non c'e' ancora un confronto. Scatta due fotografie e premi 'Confronta'."
        exit 1
    }
    $targetFile = $files[0]
}

Write-Host ("Report usato: " + $targetFile.Name)

# ============================================================
# 2. Funzioni esistenti (nomi mantenuti invariati)
# ============================================================

function Trova-Indice {
    param([string[]]$Intestazioni, [string[]]$Nomi)
    for ($i = 0; $i -lt $Intestazioni.Count; $i++) {
        foreach ($n in $Nomi) {
            if ($Intestazioni[$i] -ieq $n) { return $i }
        }
    }
    return -1
}

function Estrai-Celle {
    param([string]$Riga)
    return @($Riga.Trim().Trim("|") -split '\|' | ForEach-Object { $_.Trim() })
}

function Scrivi-Esito {
    param($E)
    $sorg = if ($E.Sorgente) { " | sorgente: " + $E.Sorgente } else { "" }
    $descrizione = switch ($E.Stato) {
        "malicious"  { "ATTENZIONE - malicious ({0}/{1} motori)" -f $E.Malicious, $E.Totale }
        "suspicious" { "DA VERIFICARE - suspicious ({0}/{1} motori)" -f $E.Suspicious, $E.Totale }
        "clean"      {
            if ($E.Totale -gt 0) { "clean (0 rilevamenti su {0} motori)" -f $E.Totale }
            else { "clean (nessuna rilevazione)" }
        }
        "trusted"    { "clean - firma digitale valida di vendor affidabile" }
        "not_found"  { "Mai visto / Da valutare manualmente (non trovato nei database)" }
        "skipped"    { "SALTATO" }
        default      { "errore" }
    }
    Write-Host ("{0} - {1}: {2} [firma: {3}{4}]" -f $E.Processo, $E.Percorso, $descrizione, $E.Firma, $sorg)
    if ($E.Note) { Write-Host ("   nota: " + $E.Note) }
    if ($E.Link) { Write-Host ("   report: " + $E.Link) }
}

function Pulisci-Chiave {
    param([string]$Testo)
    if ([string]::IsNullOrWhiteSpace($Testo)) { return "" }
    return ($Testo -replace '\s', '')
}

function Chiave-Valida {
    param([string]$Testo)
    return ($Testo -match '^[0-9a-fA-F]{64}$')
}

# ============================================================
# 3. Nuove funzioni di supporto per la pipeline a imbuto
# ============================================================

function Leggi-ChiaveProvider {
    param(
        [string]$Parametro,
        [string[]]$FileCandidati,
        [string]$EnvVar,
        [string]$RegexValidazione,
        [string]$NomeProvider
    )

    $ris = @{ Chiave = ""; Origine = "" }

    $val = Pulisci-Chiave $Parametro
    if (-not [string]::IsNullOrWhiteSpace($val)) {
        if (-not $RegexValidazione -or $val -match $RegexValidazione) {
            $ris.Chiave = $val
            $ris.Origine = "parametro"
            return $ris
        }
        Write-Host ("Nota: chiave passata per {0} non valida (lunghezza {1}). La ignoro." -f $NomeProvider, $val.Length)
    }

    foreach ($nomeFile in $FileCandidati) {
        $p = Join-Path $scriptDir $nomeFile
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $contenuto = Pulisci-Chiave (Get-Content -LiteralPath $p -Raw -ErrorAction SilentlyContinue)
        if ([string]::IsNullOrWhiteSpace($contenuto)) { continue }
        if (-not $RegexValidazione -or $contenuto -match $RegexValidazione) {
            $ris.Chiave = $contenuto
            $ris.Origine = "file '$nomeFile'"
            return $ris
        }
        Write-Host ("Nota: il file '{0}' non contiene una chiave valida per {1} (lunghezza {2})." -f $nomeFile, $NomeProvider, $contenuto.Length)
    }

    if (-not [string]::IsNullOrWhiteSpace($EnvVar)) {
        foreach ($ambito in @("Process", "User", "Machine")) {
            $ev = Pulisci-Chiave ([Environment]::GetEnvironmentVariable($EnvVar, $ambito))
            if ([string]::IsNullOrWhiteSpace($ev)) { continue }
            if (-not $RegexValidazione -or $ev -match $RegexValidazione) {
                $ris.Chiave = $ev
                $ris.Origine = "env $EnvVar ($ambito)"
                return $ris
            }
            Write-Host ("Nota: {0} ({1}) non sembra una chiave valida (lunghezza {2}). La ignoro." -f $EnvVar, $ambito, $ev.Length)
        }
    }

    return $ris
}

function Test-VendorAffidabile {
    param([string]$Subject, [string[]]$Vendors)
    if ([string]::IsNullOrWhiteSpace($Subject)) { return $null }
    foreach ($v in $Vendors) {
        if ([string]::IsNullOrWhiteSpace($v)) { continue }
        $pattern = '(?i)(^|[,\s"=])' + [regex]::Escape($v) + '($|[,\s"])'
        if ($Subject -match $pattern) { return $v }
    }
    return $null
}

function Test-CacheValida {
    param($Entry, [int]$GiorniMax)
    if ($null -eq $Entry) { return $false }
    $tsStr = ""
    if ($Entry.PSObject.Properties["timestamp"] -and $Entry.timestamp) { $tsStr = [string]$Entry.timestamp }
    elseif ($Entry.PSObject.Properties["Timestamp"] -and $Entry.Timestamp) { $tsStr = [string]$Entry.Timestamp }
    if ([string]::IsNullOrWhiteSpace($tsStr)) { return $false }

    try {
        $dt = [datetime]::Parse($tsStr, [System.Globalization.CultureInfo]::InvariantCulture)
        $eta = (Get-Date) - $dt
        return ($eta.TotalDays -le $GiorniMax -and $eta.TotalDays -ge -1)
    } catch {
        try {
            $dt2 = [datetime]::Parse($tsStr)
            $eta2 = (Get-Date) - $dt2
            return ($eta2.TotalDays -le $GiorniMax -and $eta2.TotalDays -ge -1)
        } catch {
            return $false
        }
    }
}

function Get-HttpStatusCode {
    param($ErrorRecord)
    try { return [int]$ErrorRecord.Exception.Response.StatusCode } catch { return 0 }
}

function Get-HttpResponseText {
    param($ErrorRecord)
    try {
        $stream = $ErrorRecord.Exception.Response.GetResponseStream()
        if ($null -eq $stream) { return "" }
        $reader = New-Object System.IO.StreamReader($stream)
        $txt = $reader.ReadToEnd()
        $reader.Close()
        return $txt
    } catch {
        return ""
    }
}

function Interroga-MalwareBazaar {
    param([string]$Sha256, [string]$AuthKey, [string]$Url)

    $res = @{ Risolto = $false; Stato = "not_found"; Malicious = 0; Suspicious = 0; Totale = 0; Link = ""; Note = ""; DisabilitaProvider = $false }
    $body = "query=get_info&hash=" + [uri]::EscapeDataString($Sha256)
    $headers = @{ "Auth-Key" = $AuthKey }

    try {
        $risposta = Invoke-RestMethod -Uri $Url -Method Post -Headers $headers -ContentType "application/x-www-form-urlencoded" -Body $body -TimeoutSec 25 -ErrorAction Stop
        $qStatus = [string]$risposta.query_status

        if ($qStatus -eq "ok" -and $risposta.data -and $risposta.data.Count -gt 0) {
            $d = $risposta.data[0]
            $sig = if ($d.signature) { [string]$d.signature } else { "malware noto" }
            $tags = if ($d.tags) { ($d.tags -join ", ") } else { "" }
            $det = "trovato in MalwareBazaar (firma: $sig" + $(if ($tags) { "; tag: $tags" } else { "" }) + ")"
            $res.Risolto = $true
            $res.Stato = "malicious"
            $res.Malicious = 1
            $res.Totale = 1
            $res.Link = "https://bazaar.abuse.ch/sample/" + $Sha256.ToLowerInvariant() + "/"
            $res.Note = $det
            return $res
        } elseif ($qStatus -eq "hash_not_found") {
            $res.Note = "non presente su MalwareBazaar"
            return $res
        } else {
            $res.Note = "risposta MalwareBazaar: " + $qStatus
            return $res
        }
    } catch {
        $codice = Get-HttpStatusCode $_
        if ($codice -eq 401 -or $codice -eq 403) {
            $res.Note = "chiave MalwareBazaar rifiutata (HTTP $codice): provider saltato per il resto della sessione"
            $res.DisabilitaProvider = $true
        } elseif ($codice -eq 429) {
            $res.Note = "limite richieste MalwareBazaar (HTTP 429): passo al livello successivo"
        } else {
            $res.Note = "errore MalwareBazaar: " + $_.Exception.Message
        }
        return $res
    }
}

function Interroga-MetaDefender {
    param([string]$Sha256, [string]$ApiKey, [string]$UrlBase)

    $res = @{ Risolto = $false; Stato = "not_found"; Malicious = 0; Suspicious = 0; Totale = 0; Link = ""; Note = ""; DisabilitaProvider = $false }
    $uri = $UrlBase + $Sha256
    $headers = @{ "apikey" = $ApiKey }

    try {
        $risposta = Invoke-RestMethod -Uri $uri -Method Get -Headers $headers -TimeoutSec 25 -ErrorAction Stop
        $sr = $risposta.scan_results
        if ($null -eq $sr) {
            $res.Note = "risposta MetaDefender priva di scan_results"
            return $res
        }

        $tot = [int]$sr.total_avs
        $det = [int]$sr.total_detected_avs
        $ver = [string]$sr.scan_all_result_a
        $dataId = [string]$risposta.data_id

        if ($tot -le 0) {
            $res.Note = "MetaDefender non ha ancora risultati di scansione completi"
            return $res
        }

        $res.Risolto = $true
        $res.Totale = $tot
        if ($det -ge 1) {
            $res.Stato = "malicious"
            $res.Malicious = $det
            $res.Note = ("rilevato da {0}/{1} motori su MetaDefender ({2})" -f $det, $tot, $ver)
        } else {
            $res.Stato = "clean"
            $res.Note = ("nessuna rilevazione su {0} motori MetaDefender ({1})" -f $tot, $ver)
        }
        if ($dataId) {
            $res.Link = "https://metadefender.opswat.com/results/file/" + $dataId + "/regular/overview"
        }
        return $res
    } catch {
        $codice = Get-HttpStatusCode $_
        if ($codice -eq 404) {
            $res.Note = "non presente su MetaDefender"
        } elseif ($codice -eq 401 -or $codice -eq 403) {
            $res.Note = "chiave MetaDefender rifiutata (HTTP $codice): provider saltato per il resto della sessione"
            $res.DisabilitaProvider = $true
        } elseif ($codice -eq 429) {
            $res.Note = "quota o limite MetaDefender raggiunto (HTTP 429): provider saltato per il resto della sessione"
            $res.DisabilitaProvider = $true
        } else {
            $res.Note = "errore MetaDefender: " + $_.Exception.Message
        }
        return $res
    }
}

function Interroga-VirusTotal {
    param(
        [string]$Sha256,
        [string]$ApiKey,
        [string]$UrlBase,
        [int]$TentativiMax,
        [int]$AttesaMassimaSecondi
    )

    $res = @{
        Stato = "error"; Malicious = 0; Suspicious = 0; Totale = 0; Link = ""; Note = ""
        ChiaveRifiutata = $false; QuotaEsaurita = $false; QuotaMinuti = 0
    }

    $tentativo = 0
    $fatto = $false
    while (-not $fatto -and $tentativo -lt $TentativiMax) {
        $tentativo++
        try {
            $risposta = Invoke-RestMethod -Uri ($UrlBase + $Sha256) -Headers @{ "x-apikey" = $ApiKey } -Method Get -TimeoutSec 30 -ErrorAction Stop
            $stats = $risposta.data.attributes.last_analysis_stats
            $mal = [int]$stats.malicious
            $sus = [int]$stats.suspicious
            $tot = [int]$stats.malicious + [int]$stats.suspicious + [int]$stats.undetected + [int]$stats.harmless + [int]$stats.timeout

            if ($mal -ge 1) { $res.Stato = "malicious" }
            elseif ($sus -ge 1) { $res.Stato = "suspicious" }
            else { $res.Stato = "clean" }

            $res.Malicious = $mal
            $res.Suspicious = $sus
            $res.Totale = $tot
            $res.Link = "https://www.virustotal.com/gui/file/" + $Sha256
            $fatto = $true
        } catch {
            $codice = Get-HttpStatusCode $_
            if ($codice -eq 404) {
                $res.Stato = "not_found"
                $res.Note = "Mai visto su VirusTotal / Da valutare manualmente (nessun upload effettuato)"
                $fatto = $true
            } elseif ($codice -eq 429) {
                $attesa = 30
                try {
                    $retryAfter = $_.Exception.Response.Headers["Retry-After"]
                    if ($retryAfter) { $attesa = [int]$retryAfter }
                } catch {}
                if ($attesa -gt $AttesaMassimaSecondi) {
                    $res.QuotaMinuti = [Math]::Ceiling($attesa / 60)
                    $res.Stato = "skipped"
                    $res.Note = ("quota VirusTotal esaurita: riprova fra circa {0} minuti" -f $res.QuotaMinuti)
                    $res.QuotaEsaurita = $true
                    $fatto = $true
                } else {
                    Write-Host ("ATTESA - limite richieste VirusTotal (429), attendo {0} secondi (tentativo {1} di {2})..." -f $attesa, $tentativo, $TentativiMax)
                    Start-Sleep -Seconds $attesa
                }
            } elseif ($codice -eq 401 -or $codice -eq 403) {
                $res.Stato = "error"
                $res.Note = "chiave API rifiutata da VirusTotal (HTTP $codice)"
                $res.ChiaveRifiutata = $true
                $fatto = $true
            } else {
                $res.Stato = "error"
                $res.Note = "errore VirusTotal: " + $_.Exception.Message
                $fatto = $true
            }
        }
    }

    if (-not $fatto) {
        $res.Stato = "error"
        $res.Note = "troppi tentativi falliti per il limite di richieste VirusTotal (HTTP 429)"
    }

    return $res
}

function Aggiungi-WhitelistSicuro {
    param([string]$PercorsoWhitelist, [object[]]$Candidati)
    $aggiunti = 0
    $giaPresenti = 0

    if (-not (Test-Path -LiteralPath $PercorsoWhitelist)) {
        [System.IO.File]::WriteAllText($PercorsoWhitelist, "# Whitelist locale Stato Sistema`r`n", (New-Object System.Text.UTF8Encoding($false)))
    }

    $esistentiNorm = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
    $hashEsistenti = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($l in @(Get-Content -LiteralPath $PercorsoWhitelist -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        $t = ([string]$l).Trim()
        if ($t -eq "") { continue }
        if ($t -match '#\s*sha256=([0-9a-fA-F]{64})') {
            [void]$hashEsistenti.Add($matches[1].ToUpperInvariant())
        }
        $parte = ($t -split '#', 2)[0].Trim().Trim('"').Replace("/", "\")
        if ($parte -ne "") { [void]$esistentiNorm.Add($parte.ToLowerInvariant()) }
    }

    foreach ($c in $Candidati) {
        $pClean = ([string]$c.Percorso).Trim().Trim('"')
        if ([string]::IsNullOrWhiteSpace($pClean)) { continue }
        $pNorm = $pClean.Replace("/", "\").ToLowerInvariant()
        $hUp = ([string]$c.Hash).ToUpperInvariant()

        if ($esistentiNorm.Contains($pNorm) -or ($hUp -match '^[0-9A-F]{64}$' -and $hashEsistenti.Contains($hUp))) {
            $giaPresenti++
            continue
        }

        Add-Content -LiteralPath $PercorsoWhitelist -Value $pClean -Encoding UTF8
        [void]$esistentiNorm.Add($pNorm)
        if ($hUp -match '^[0-9A-F]{64}$') { [void]$hashEsistenti.Add($hUp) }
        $aggiunti++
    }

    return @{ Aggiunti = $aggiunti; GiaPresenti = $giaPresenti }
}

# ============================================================
# 4. Carica whitelist e leggi le voci sospette dal report
# ============================================================

$wlPath = $Config.WhitelistPath
$wlNames = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
$wlExact = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
$wlPrefixes = New-Object System.Collections.Generic.List[string]

if (Test-Path -LiteralPath $wlPath) {
    foreach ($wLine in @(Get-Content -LiteralPath $wlPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        $wt = ([string]$wLine).Trim().Trim('"')
        if ($wt -eq "" -or $wt.StartsWith("#") -or $wt.ToLowerInvariant().StartsWith("publisher:")) { continue }
        $wExp = [Environment]::ExpandEnvironmentVariables($wt)
        if ($wExp -match '[\\/:]') {
            $wNorm = $wExp.Replace("/", "\").ToLowerInvariant()
            if ($wNorm.EndsWith("\")) { $wlPrefixes.Add($wNorm) }
            else {
                [void]$wlExact.Add($wNorm)
                if (-not $wNorm.EndsWith(".exe") -and -not $wNorm.EndsWith(".dll") -and -not $wNorm.EndsWith(".bat") -and -not $wNorm.EndsWith(".ps1")) {
                    $wlPrefixes.Add($wNorm + "\")
                }
            }
        } else {
            [void]$wlNames.Add($wExp)
        }
    }
}

function Test-InWhitelistVT {
    param([string]$Nome, [string]$Percorso)
    if ($Nome -and $wlNames.Contains([System.IO.Path]::GetFileName($Nome.Trim()))) { return $true }
    if ($Percorso -and $Percorso -ne "N/A") {
        $pClean = $Percorso.Trim().Trim('"')
        $pNorm = $pClean.Replace("/", "\").ToLowerInvariant()
        if ($wlExact.Contains($pNorm)) { return $true }
        foreach ($pref in $wlPrefixes) {
            if ($pNorm.StartsWith($pref)) { return $true }
        }
        $leaf = [System.IO.Path]::GetFileName($pClean)
        if ($leaf -and $wlNames.Contains($leaf)) { return $true }
    }
    return $false
}

$reportLines = @(Get-Content -LiteralPath $targetFile.FullName -Encoding UTF8)

$vociTrovate = New-Object System.Collections.ArrayList
$vistiPercorsi = @{}
$saltatiWhitelist = 0

$inSezioneUtile = $false
$intestazioni = $null
$aspettaSeparatore = $false
$idxPercorso = -1
$idxVerdetto = -1
$idxProcesso = -1

foreach ($line in $reportLines) {
    $tt = $line.Trim()

    if ($tt.StartsWith("### ")) {
        $sottoSezione = $tt.Substring(4).Trim()
        if ($IncludiGiaPresenti) {
            $inSezioneUtile = ($sottoSezione -match '^(Nuovi|Ancora presenti)')
        } else {
            $inSezioneUtile = ($sottoSezione -match '^Nuovi')
        }
        $intestazioni = $null
        $aspettaSeparatore = $false
        continue
    }
    if ($tt.StartsWith("## ")) {
        $inSezioneUtile = $false
        $intestazioni = $null
        $aspettaSeparatore = $false
        continue
    }
    if (-not $inSezioneUtile) { continue }
    if (-not $tt.StartsWith("|")) { continue }

    if ($null -eq $intestazioni) {
        $intestazioni = Estrai-Celle $tt
        $idxPercorso = Trova-Indice $intestazioni @("Percorso", "Programma", "Eseguibile")
        $idxVerdetto = Trova-Indice $intestazioni @("Verdetto")
        $idxProcesso = Trova-Indice $intestazioni @("Processo", "Programma", "Nome")
        $aspettaSeparatore = $true
        continue
    }
    if ($aspettaSeparatore) { $aspettaSeparatore = $false; continue }

    if ($idxPercorso -lt 0 -or $idxVerdetto -lt 0) { continue }

    $celle = Estrai-Celle $tt
    if ($celle.Count -le [Math]::Max($idxPercorso, $idxVerdetto)) { continue }

    $percorso = $celle[$idxPercorso]
    $verdetto = $celle[$idxVerdetto]
    if ([string]::IsNullOrWhiteSpace($percorso) -or $percorso -eq "N/A") { continue }
    if ($verdetto -notmatch 'DA VERIFICARE|SOSPETTO') { continue }

    if ($idxProcesso -ge 0 -and $celle.Count -gt $idxProcesso) { $nomeProcesso = $celle[$idxProcesso] }
    else { $nomeProcesso = Split-Path -Path $percorso -Leaf }

    if (Test-InWhitelistVT -Nome $nomeProcesso -Percorso $percorso) {
        $saltatiWhitelist++
        continue
    }

    $chiavePercorso = $percorso.ToLowerInvariant()
    if ($vistiPercorsi.ContainsKey($chiavePercorso)) { continue }
    $vistiPercorsi[$chiavePercorso] = $true

    [void]$vociTrovate.Add([PSCustomObject]@{
        Processo       = $nomeProcesso
        Percorso       = $percorso
        VerdettoReport = $verdetto
    })
}

if ($saltatiWhitelist -gt 0) {
    Write-Host ("Saltati {0} riferimenti presenti nella whitelist locale." -f $saltatiWhitelist)
}

if ($vociTrovate.Count -eq 0) {
    Write-Host "Nessuna nuova voce DA VERIFICARE o SOSPETTO trovata nel report. Niente da controllare."
    exit 0
}

Write-Host ("Trovate {0} voci uniche da analizzare con la pipeline a imbuto." -f $vociTrovate.Count)

# ============================================================
# 5. Carica le chiavi API (opzionali per singolo provider)
# ============================================================

$mbKeyInfo = Leggi-ChiaveProvider -Parametro $MalwareBazaarApiKey -FileCandidati $Config.MalwareBazaarKeyFiles -EnvVar $Config.MalwareBazaarEnvVar -RegexValidazione '^[0-9a-zA-Z_-]{16,128}$' -NomeProvider "MalwareBazaar"
$mdKeyInfo = Leggi-ChiaveProvider -Parametro $MetaDefenderApiKey  -FileCandidati $Config.MetaDefenderKeyFiles  -EnvVar $Config.MetaDefenderEnvVar  -RegexValidazione '^[0-9a-zA-Z_-]{16,128}$' -NomeProvider "MetaDefender"
$vtKeyInfo = Leggi-ChiaveProvider -Parametro $ApiKey              -FileCandidati $Config.VirusTotalKeyFiles    -EnvVar $Config.VirusTotalEnvVar    -RegexValidazione '^[0-9a-fA-F]{64}$'        -NomeProvider "VirusTotal"

$mbAttivo = (-not [string]::IsNullOrWhiteSpace($mbKeyInfo.Chiave))
$mdAttivo = (-not [string]::IsNullOrWhiteSpace($mdKeyInfo.Chiave))
$vtAttivo = (-not [string]::IsNullOrWhiteSpace($vtKeyInfo.Chiave))

Write-Host ("Livelli attivi: Firma locale [SI] | MalwareBazaar [{0}] | MetaDefender [{1}] | VirusTotal [{2}, pausa >= {3}s]" -f `
    $(if ($mbAttivo) { "SI - " + $mbKeyInfo.Origine } else { "saltato" }), `
    $(if ($mdAttivo) { "SI - " + $mdKeyInfo.Origine } else { "saltato" }), `
    $(if ($vtAttivo) { "SI - " + $vtKeyInfo.Origine } else { "saltato" }), `
    $Config.PausaMinimaVTSecondi)
Write-Host ""

# ============================================================
# 6. Carica la cache locale (scadenza 7 giorni)
# ============================================================

$cachePath = $Config.CachePath
$cache = @{}
if (Test-Path -LiteralPath $cachePath) {
    try {
        $raw = Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($p in $raw.PSObject.Properties) { $cache[$p.Name.ToUpperInvariant()] = $p.Value }
    } catch { $cache = @{} }
}

# ============================================================
# 7. FASE 1-3: Hash SHA-256, deduplica, cache locale e firma
# ============================================================

$risultati = New-Object System.Collections.ArrayList
$codaCloud = New-Object System.Collections.ArrayList
$vistiHash = @{}
$nCacheHit = 0
$nFirmaFidati = 0

foreach ($voce in $vociTrovate) {
    $esito = [PSCustomObject]@{
        Processo       = $voce.Processo
        Percorso       = $voce.Percorso
        VerdettoReport = $voce.VerdettoReport
        Firma          = "N/D"
        VendorFirma    = ""
        Hash           = ""
        Stato          = ""
        Sorgente       = ""
        Malicious      = 0
        Suspicious     = 0
        Totale         = 0
        Link           = ""
        Note           = ""
        Timestamp      = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    }

    if (-not (Test-Path -LiteralPath $voce.Percorso)) {
        $esito.Stato = "skipped"
        $esito.Sorgente = "Locale"
        $esito.Note = "file non trovato su disco (rimosso o percorso non leggibile)"
        [void]$risultati.Add($esito)
        Scrivi-Esito $esito
        continue
    }

    try {
        $esito.Hash = (Get-FileHash -LiteralPath $voce.Percorso -Algorithm SHA256 -ErrorAction Stop).Hash.ToUpperInvariant()
    } catch {
        $esito.Stato = "error"
        $esito.Sorgente = "Locale"
        $esito.Note = "impossibile calcolare l'hash SHA-256: " + $_.Exception.Message
        [void]$risultati.Add($esito)
        Scrivi-Esito $esito
        continue
    }

    $hashUpper = $esito.Hash
    if ($vistiHash.ContainsKey($hashUpper)) {
        $esito.Stato = "skipped"
        $esito.Sorgente = "Deduplica"
        $esito.Note = "hash SHA-256 identico a un file gia' inserito in questa sessione"
        [void]$risultati.Add($esito)
        Scrivi-Esito $esito
        continue
    }
    $vistiHash[$hashUpper] = $true

    # Controlla firma digitale Authenticode (sempre utile per il report)
    $sigObj = $null
    try {
        $sigObj = Get-AuthenticodeSignature -FilePath $voce.Percorso -ErrorAction Stop
        $esito.Firma = [string]$sigObj.Status
    } catch {
        $esito.Firma = "N/D"
    }

    # Livello 2: Cache locale (se non scaduta)
    if ($cache.ContainsKey($hashUpper) -and (Test-CacheValida -Entry $cache[$hashUpper] -GiorniMax $Config.CacheGiorniValidita)) {
        $c = $cache[$hashUpper]
        $statoC = if ($c.PSObject.Properties["esito"] -and $c.esito) { [string]$c.esito } else { [string]$c.Stato }
        $sorgC  = if ($c.PSObject.Properties["sorgente"] -and $c.sorgente) { [string]$c.sorgente } else { "Cache" }
        $detC   = if ($c.PSObject.Properties["dettagli"] -and $c.dettagli) { [string]$c.dettagli } else { "" }
        $tsC    = if ($c.PSObject.Properties["timestamp"] -and $c.timestamp) { [string]$c.timestamp } else { [string]$c.Timestamp }

        $esito.Stato = $statoC
        $esito.Sorgente = "Cache (" + $sorgC + ")"
        $esito.Malicious = if ($c.PSObject.Properties["Malicious"]) { [int]$c.Malicious } else { 0 }
        $esito.Suspicious = if ($c.PSObject.Properties["Suspicious"]) { [int]$c.Suspicious } else { 0 }
        $esito.Totale = if ($c.PSObject.Properties["Totale"]) { [int]$c.Totale } else { 0 }
        $esito.Link = if ($c.PSObject.Properties["Link"]) { [string]$c.Link } else { "" }
        $esito.Note = ("risultato dalla cache locale ({0}){1}" -f $tsC, $(if ($detC) { " - " + $detC } else { "" }))
        $nCacheHit++
        [void]$risultati.Add($esito)
        Scrivi-Esito $esito
        continue
    }

    # Livello 3: Filtro di fiducia locale (firma Authenticode Valid di vendor fidato)
    if ($sigObj -and [string]$sigObj.Status -eq "Valid" -and $sigObj.SignerCertificate) {
        $subj = [string]$sigObj.SignerCertificate.Subject
        $vendorTrovato = Test-VendorAffidabile -Subject $subj -Vendors $Config.VendorAffidabili
        if ($vendorTrovato) {
            $esito.Stato = "trusted"
            $esito.Sorgente = "Firma"
            $esito.VendorFirma = $vendorTrovato
            $esito.Note = "firma digitale valida di vendor affidabile ($vendorTrovato): API cloud saltate"
            $nFirmaFidati++

            $cache[$hashUpper] = [PSCustomObject]@{
                sha256     = $hashUpper
                esito      = "trusted"
                sorgente   = "Firma"
                dettagli   = $esito.Note
                timestamp  = $esito.Timestamp
                Stato      = "trusted"
                Malicious  = 0
                Suspicious = 0
                Totale     = 0
                Link       = ""
            }
            [void]$risultati.Add($esito)
            Scrivi-Esito $esito
            continue
        }
    }

    [void]$codaCloud.Add($esito)
}

# ============================================================
# 8. FASE 4: Lookup hash in cascata (MalwareBazaar -> MetaDefender)
# ============================================================

$codaVT = New-Object System.Collections.ArrayList

if ($codaCloud.Count -gt 0) {
    Write-Host ""
    Write-Host ("Avvio controllo online su {0} hash non ancora risolti in locale (nessun file verra' caricato)." -f $codaCloud.Count)

    foreach ($esito in $codaCloud) {
        $hashUpper = $esito.Hash
        $risolto = $false
        $noteAccum = New-Object System.Collections.Generic.List[string]

        # 4a) MalwareBazaar (abuse.ch)
        if ($mbAttivo -and -not $risolto) {
            $mbRes = Interroga-MalwareBazaar -Sha256 $hashUpper -AuthKey $mbKeyInfo.Chiave -Url $Config.MalwareBazaarUrl
            if ($mbRes.DisabilitaProvider) { $mbAttivo = $false }
            if ($mbRes.Note) { $noteAccum.Add($mbRes.Note) }
            if ($mbRes.Risolto) {
                $esito.Stato = $mbRes.Stato
                $esito.Sorgente = "MalwareBazaar"
                $esito.Malicious = $mbRes.Malicious
                $esito.Suspicious = $mbRes.Suspicious
                $esito.Totale = $mbRes.Totale
                $esito.Link = $mbRes.Link
                $esito.Note = $mbRes.Note
                $risolto = $true
            }
        }

        # 4b) MetaDefender Cloud (OPSWAT)
        if ($mdAttivo -and -not $risolto) {
            $mdRes = Interroga-MetaDefender -Sha256 $hashUpper -ApiKey $mdKeyInfo.Chiave -UrlBase $Config.MetaDefenderUrlBase
            if ($mdRes.DisabilitaProvider) { $mdAttivo = $false }
            if ($mdRes.Note) { $noteAccum.Add($mdRes.Note) }
            if ($mdRes.Risolto) {
                $esito.Stato = $mdRes.Stato
                $esito.Sorgente = "MetaDefender"
                $esito.Malicious = $mdRes.Malicious
                $esito.Suspicious = $mdRes.Suspicious
                $esito.Totale = $mdRes.Totale
                $esito.Link = $mdRes.Link
                $esito.Note = $mdRes.Note
                $risolto = $true
            }
        }

        if ($risolto) {
            $cache[$hashUpper] = [PSCustomObject]@{
                sha256     = $hashUpper
                esito      = $esito.Stato
                sorgente   = $esito.Sorgente
                dettagli   = $esito.Note
                timestamp  = $esito.Timestamp
                Stato      = $esito.Stato
                Malicious  = $esito.Malicious
                Suspicious = $esito.Suspicious
                Totale     = $esito.Totale
                Link       = $esito.Link
            }
            [void]$risultati.Add($esito)
            Scrivi-Esito $esito
        } else {
            if ($noteAccum.Count -gt 0) { $esito.Note = ($noteAccum -join "; ") }
            [void]$codaVT.Add($esito)
        }
    }
}

# ============================================================
# 9. FASE 5: Coda rate-limited su VirusTotal (fallback finale)
# ============================================================

$richiesteVT = 0
$chiaveVTRifiutata = $false
$quotaVTEsaurita = $false
$quotaMinuti = 0

if ($codaVT.Count -gt 0) {
    Write-Host ""
    if (-not $vtAttivo) {
        Write-Host ("{0} hash rimasti sconosciuti, ma nessuna chiave VirusTotal valida trovata: li segno come 'not_found'." -f $codaVT.Count)
        foreach ($esito in $codaVT) {
            $esito.Stato = "not_found"
            $esito.Sorgente = "Nessun fallback VT"
            $esito.Note = ($(if ($esito.Note) { $esito.Note + "; " } else { "" }) + "VirusTotal saltato (chiave API mancante o non valida)")
            [void]$risultati.Add($esito)
            Scrivi-Esito $esito
        }
    } else {
        Write-Host ("Fallback VirusTotal: {0} hash sconosciuti in coda (pausa minima {1} secondi tra le richieste)." -f $codaVT.Count, $Config.PausaMinimaVTSecondi)
        for ($idx = 0; $idx -lt $codaVT.Count; $idx++) {
            $esito = $codaVT[$idx]
            $hashUpper = $esito.Hash

            if ($quotaVTEsaurita) {
                $esito.Stato = "skipped"
                $esito.Sorgente = "VirusTotal"
                $esito.Note = "quota VirusTotal esaurita: verifica non eseguita"
                [void]$risultati.Add($esito)
                Scrivi-Esito $esito
                continue
            }

            if ($chiaveVTRifiutata) {
                $esito.Stato = "skipped"
                $esito.Sorgente = "VirusTotal"
                $esito.Note = "chiave API VirusTotal rifiutata: verifica non eseguita"
                [void]$risultati.Add($esito)
                Scrivi-Esito $esito
                continue
            }

            if ($richiesteVT -ge $LimiteGiornaliero) {
                $esito.Stato = "skipped"
                $esito.Sorgente = "VirusTotal"
                $esito.Note = "raggiunto il limite giornaliero impostato"
                [void]$risultati.Add($esito)
                Scrivi-Esito $esito
                continue
            }

            # Rispetta almeno 16 secondi tra una richiesta VT e la successiva
            if ($richiesteVT -gt 0) {
                Write-Host ("Attesa rate-limit VirusTotal: {0} secondi..." -f $Config.PausaMinimaVTSecondi)
                Start-Sleep -Seconds $Config.PausaMinimaVTSecondi
            }

            $vtRes = Interroga-VirusTotal -Sha256 $hashUpper -ApiKey $vtKeyInfo.Chiave -UrlBase $Config.VirusTotalUrlBase -TentativiMax $TentativiMax -AttesaMassimaSecondi $AttesaMassimaSecondi
            $richiesteVT++

            $esito.Stato = $vtRes.Stato
            $esito.Sorgente = "VirusTotal"
            $esito.Malicious = $vtRes.Malicious
            $esito.Suspicious = $vtRes.Suspicious
            $esito.Totale = $vtRes.Totale
            $esito.Link = $vtRes.Link
            $esito.Note = $vtRes.Note

            if ($vtRes.ChiaveRifiutata) { $chiaveVTRifiutata = $true }
            if ($vtRes.QuotaEsaurita) {
                $quotaVTEsaurita = $true
                $quotaMinuti = $vtRes.QuotaMinuti
            }

            if ($esito.Stato -ne "error" -and $esito.Stato -ne "skipped") {
                $cache[$hashUpper] = [PSCustomObject]@{
                    sha256     = $hashUpper
                    esito      = $esito.Stato
                    sorgente   = "VirusTotal"
                    dettagli   = $esito.Note
                    timestamp  = $esito.Timestamp
                    Stato      = $esito.Stato
                    Malicious  = $esito.Malicious
                    Suspicious = $esito.Suspicious
                    Totale     = $esito.Totale
                    Link       = $esito.Link
                }
            }

            [void]$risultati.Add($esito)
            Scrivi-Esito $esito
        }
    }
}

# ============================================================
# 10. Salva cache e riepilogo su disco
# ============================================================

try {
    $cache | ConvertTo-Json -Depth 5 | Out-File -LiteralPath $cachePath -Encoding utf8
} catch { Write-Host ("Non riesco a salvare la cache: " + $_.Exception.Message) }

$bollino = Get-Date -Format "yyyyMMdd_HHmmss"
$outJson = Join-Path $photoDir ("virustotal-risultati_" + $bollino + ".json")
$outCsv  = Join-Path $photoDir ("virustotal-risultati_" + $bollino + ".csv")

try { $risultati | ConvertTo-Json -Depth 5 | Out-File -LiteralPath $outJson -Encoding utf8 } catch {}
try { $risultati | Select-Object Processo, Percorso, Hash, Firma, Sorgente, Stato, Malicious, Suspicious, Totale, Link, Note, Timestamp | Export-Csv -LiteralPath $outCsv -NoTypeInformation -Encoding UTF8 } catch {}

$nMal = @($risultati | Where-Object { $_.Stato -eq "malicious" }).Count
$nSus = @($risultati | Where-Object { $_.Stato -eq "suspicious" }).Count
$nOk  = @($risultati | Where-Object { $_.Stato -eq "clean" -or $_.Stato -eq "trusted" }).Count
$nNf  = @($risultati | Where-Object { $_.Stato -eq "not_found" }).Count
$nAlt = $risultati.Count - $nMal - $nSus - $nOk - $nNf

Write-Host ""
if ($quotaVTEsaurita) {
    Write-Host ("VirusTotal ha esaurito la quota gratuita: riprova fra circa {0} minuti." -f $quotaMinuti)
}
if ($chiaveVTRifiutata) {
    Write-Host ("VirusTotal ha rifiutato la chiave API (401/403). Sorgente usata: " + $vtKeyInfo.Origine + ".")
}

Write-Host ("Verifica completata: {0} malicious, {1} suspicious, {2} clean/affidabili (cache: {3}, firma: {4}), {5} mai visti, {6} saltati/errori." -f $nMal, $nSus, $nOk, $nCacheHit, $nFirmaFidati, $nNf, $nAlt)
Write-Host ("Richieste inviate a VirusTotal in questa sessione: {0}" -f $richiesteVT)
Write-Host ("Riepilogo salvato: " + $outJson)
Write-Host ("Riepilogo salvato: " + $outCsv)

# ============================================================
# 11. Conferma finale e aggiornamento whitelist.txt
#     Solo file puliti / affidabili; mai dubbi, 404 o malevoli.
# ============================================================

$candidatiWL = @($risultati | Where-Object { $_.Stato -eq "clean" -or $_.Stato -eq "trusted" })

if ($candidatiWL.Count -gt 0) {
    Write-Host ""
    Write-Host ("File che hanno superato i controlli (candidabili per whitelist.txt): {0}" -f $candidatiWL.Count)
    for ($i = 0; $i -lt $candidatiWL.Count; $i++) {
        $c = $candidatiWL[$i]
        Write-Host ("  {0}) {1} [{2}] - {3}" -f ($i + 1), $c.Processo, $c.Sorgente, $c.Percorso)
    }

    if ($NoPrompt) {
        # Modalita' GUI: passa i candidati codificati in base64 per il dialogo WPF di conferma
        foreach ($c in $candidatiWL) {
            $payload = [PSCustomObject]@{
                Processo = [string]$c.Processo
                Percorso = [string]$c.Percorso
                Hash     = [string]$c.Hash
                Sorgente = [string]$c.Sorgente
                Stato    = [string]$c.Stato
            } | ConvertTo-Json -Compress
            $b64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($payload))
            Write-Host ("#WL-CAND|" + $b64)
        }
    } else {
        Write-Host ""
        $rispostaUtente = Read-Host ("Vuoi aggiungere questi {0} file a whitelist.txt? (S/N)" -f $candidatiWL.Count)
        if ($rispostaUtente -match '^(?i)(s|si|y|yes)$') {
            $esitoWl = Aggiungi-WhitelistSicuro -PercorsoWhitelist $wlPath -Candidati $candidatiWL
            Write-Host ("Whitelist aggiornata: {0} aggiunti, {1} gia' presenti." -f $esitoWl.Aggiunti, $esitoWl.GiaPresenti)
        } else {
            Write-Host "Nessuna modifica effettuata a whitelist.txt."
        }
    }
} else {
    Write-Host ""
    Write-Host "Nessun file approvato da proporre per whitelist.txt."
}

if ($nMal -gt 0 -or $nSus -gt 0 -or $nNf -gt 0) {
    Write-Host ("Nota: {0} file dubbi/non trovati e {1} malevoli/sospetti restano FUORI da whitelist.txt." -f $nNf, ($nMal + $nSus))
}
