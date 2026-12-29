# ============================================================
# INVIA GEMINI - manda il resoconto a Gemini e restituisce la risposta
# ------------------------------------------------------------
# Legge 'resoconto.txt' e lo invia alle API di Google Gemini.
# Chiamato da interfaccia.ps1 (pulsante "Invia resoconto IA").
#
# La chiave API si legge da, in quest'ordine:
#   1) parametro -ApiKey (modello predefinito: gemini-3.5-flash-lite)
#   2) file nella cartella del programma: 'gemini api.txt',
#      'chiave-gemini.txt', 'gemini-api-key.txt'
#      (dentro solo la chiave, presa da Google AI Studio)
#   3) variabile d'ambiente GEMINI_API_KEY
#
# Uscita (righe usate da interfaccia.ps1):
#   #IA-STATO|<messaggio di avanzamento>
#   #IA-META|<modello>|<data ora>
#   #IA-TESTO|<testo risposta in base64 UTF-8>
#   #IA-NOTA|<avviso>
#   #IA-ERRORE|<messaggio>
#
# Solo lettura sul sistema: l'unica azione e' la chiamata di rete.
# La chiave non viene mai stampata.
# ============================================================

param(
    [string]$Resoconto = "resoconto.txt",
    [string]$Modello = "gemini-3.5-flash-lite",
    [string]$ApiKey = ""
)

$ErrorActionPreference = "Stop"
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }

$script:uscitaErrore = ""

function Scrivi-Errore {
    param([string]$Messaggio)
    $m = (([string]$Messaggio) -replace '[\r\n]+', ' ').Trim()
    if ($m -eq "") { $m = "Errore sconosciuto durante l'invio." }
    Write-Output ("#IA-ERRORE|" + $m)
}

function Pulisci-Chiave {
    param($Valore)
    if ($null -eq $Valore) { return "" }
    $t = ([string]$Valore).Trim([char]0xFEFF, ' ', "`t", "`r", "`n", '"', "'")
    $t = $t -replace '\s', ''
    return $t
}

function Chiave-Valida {
    param([string]$Valore)
    if ([string]::IsNullOrWhiteSpace($Valore)) { return $false }
    if ($Valore.Length -lt 20 -or $Valore.Length -gt 200) { return $false }
    if ($Valore -notmatch '^[A-Za-z0-9_.\-]+$') { return $false }
    return $true
}

function Leggi-Chiave {
    param([string]$DaParametro)

    $k = Pulisci-Chiave $DaParametro
    if (Chiave-Valida $k) { return $k }

    foreach ($nomeFile in @("gemini api.txt", "chiave-gemini.txt", "gemini-api-key.txt")) {
        $percorso = Join-Path $scriptDir $nomeFile
        if (-not (Test-Path -LiteralPath $percorso)) { continue }
        $contenuto = Pulisci-Chiave (Get-Content -LiteralPath $percorso -Raw -ErrorAction SilentlyContinue)
        if (Chiave-Valida $contenuto) { return $contenuto }
        $script:uscitaErrore += "Il file '$nomeFile' non contiene una chiave valida. "
    }

    $envKey = Pulisci-Chiave ([Environment]::GetEnvironmentVariable("GEMINI_API_KEY"))
    if (Chiave-Valida $envKey) { return $envKey }

    return ""
}

function Testo-ErroreHttp {
    param($Err)

    $resp = $null
    $codice = 0
    $msgApi = ""
    try { $resp = $Err.Exception.Response } catch { }
    if ($null -ne $resp) {
        try { $codice = [int]$resp.StatusCode } catch { $codice = 0 }
        try {
            $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
            $corpo = $sr.ReadToEnd()
            $sr.Close()
            $j = $corpo | ConvertFrom-Json
            if ($null -ne $j.error -and $j.error.message) { $msgApi = [string]$j.error.message }
        } catch { }
    }
    if ([string]::IsNullOrWhiteSpace($msgApi)) {
        try { $msgApi = [string]$Err.Exception.Message } catch { $msgApi = "errore sconosciuto" }
    }

    if ($codice -eq 0) {
        if ($msgApi -match 'timeout|scadut|timed out') {
            return "Tempo scaduto: Gemini non ha risposto in tempo. Riprova tra poco."
        }
        return ("Problema di rete: impossibile raggiungere Gemini. Controlla la connessione. Dettaglio: " + $msgApi)
    }
    switch ($codice) {
        400 {
            if ($msgApi -match 'API key|API_KEY|key not valid|invalid') {
                return "Chiave API non valida. Controlla il contenuto del file 'gemini api.txt'."
            }
            return ("Richiesta non valida (codice 400): " + $msgApi)
        }
        401 { return "Chiave API non valida (codice 401). Controlla il file 'gemini api.txt'." }
        403 { return ("Accesso negato (codice 403): la chiave non e' abilitata per Gemini. Dettaglio: " + $msgApi) }
        404 { return ("Modello non disponibile (codice 404). Dettaglio: " + $msgApi) }
        429 { return "Limite del piano gratuito raggiunto (codice 429). Aspetta qualche minuto e riprova." }
        500 { return "Errore interno di Gemini (codice 500). Riprova piu' tardi." }
        503 { return "Gemini non e' disponibile in questo momento (codice 503). Riprova piu' tardi." }
    }
    return ("Errore Gemini (codice " + $codice + "): " + $msgApi)
}

function Get-ModelliCandidati {
    param([string]$Chiave, [string]$Richiesto)

    $lista = New-Object System.Collections.ArrayList
    $visti = @{}
    $aggiungi = {
        param([string]$m)
        $m = ([string]$m) -replace '^models/', ''
        if ([string]::IsNullOrWhiteSpace($m)) { return }
        if (-not $visti.ContainsKey($m)) { $visti[$m] = $true; [void]$lista.Add($m) }
    }

    if (-not [string]::IsNullOrWhiteSpace($Richiesto) -and $Richiesto -ne "auto") {
        & $aggiungi $Richiesto
    }

    try {
        $uri = "https://generativelanguage.googleapis.com/v1beta/models?pageSize=200"
        $risp = Invoke-RestMethod -Method Get -Uri $uri -Headers @{ "x-goog-api-key" = $Chiave } -TimeoutSec 30
        $buoni = New-Object System.Collections.ArrayList
        foreach ($m in @($risp.models)) {
            $nome = [string]$m.name
            if ($nome -notmatch '^models/gemini-[0-9a-z.\-]*flash') { continue }
            if ($nome -match 'preview|exp|tts|image|audio|live|native|embed|thinking') { continue }
            $metodi = @($m.supportedGenerationMethods)
            if ($metodi -notcontains "generateContent") { continue }
            [void]$buoni.Add($nome)
        }
        $info = @()
        foreach ($n in $buoni) {
            $stabile = $false
            $versione = 0.0
            if ($n -match '-flash$') { $stabile = $true }
            if ($n -match 'gemini-(\d+)(?:\.(\d+))?-flash') {
                $minore = "0"
                if ($Matches[2]) { $minore = [string]$Matches[2] }
                $versione = [double]([string]$Matches[1] + "." + $minore)
            }
            $info += [PSCustomObject]@{ Nome = $n; Stabile = $stabile; Versione = $versione }
        }
        $ordinati = @($info | Sort-Object @{ Expression = { $_.Stabile }; Descending = $true }, @{ Expression = { $_.Versione }; Descending = $true } | Select-Object -First 4)
        foreach ($x in $ordinati) { & $aggiungi $x.Nome }
    } catch { }

    & $aggiungi "gemini-3.5-flash-lite"
    & $aggiungi "gemini-flash-lite-latest"
    & $aggiungi "gemini-flash-latest"
    & $aggiungi "gemini-2.5-flash-lite"
    return @($lista.ToArray())
}

$promptSistema = @'
Sei un analista di sicurezza informatica esperto di Windows.
Ricevi il contenuto di 'resoconto.txt', prodotto dall'utility "Stato Sistema": e' il confronto tra due fotografie dello stato di un computer (prima e dopo una modifica).
Analizza SOLO i dati presenti nel resoconto. Non inventare programmi, percorsi, porte o servizi che non compaiono nel testo.
Dai un'opinione breve e sintetica, in italiano semplice e adatto a un utente non tecnico.
Usa titoli Markdown esattamente in questo ordine:
## Cosa e' cambiato
## Da controllare subito
## Cosa puo' essere normale
## Consigli pratici
Regole:
- Sii molto conciso: al massimo 120 parole in tutto. Frasi brevi, elenchi puntati con al massimo 2-3 voci per sezione.
- Vai subito al punto: niente introduzioni, ripetizioni o premesse.
- Se qualcosa e' sospetto, scrivi il nome esatto trovato nel resoconto e spiega in una frase perche' lo e'.
- Se un elemento e' gia' presente prima e non e' cambiato, non allarmare.
- Se non c'e' nulla di preoccupante, dillo chiaramente nella prima sezione.
- Nei consigli proponi solo azioni sicure e reversibili; non proporre comandi rischiosi.
'@

try {
    # 1. Legge il resoconto
    $resPath = $Resoconto
    if (-not [System.IO.Path]::IsPathRooted($resPath)) {
        $resPath = Join-Path $scriptDir $Resoconto
    }
    if (-not (Test-Path -LiteralPath $resPath)) {
        Scrivi-Errore "File resoconto.txt non trovato. Premi prima 'Crea resoconto per AI'."
        return
    }
    $testo = [string](Get-Content -LiteralPath $resPath -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)
    $testo = $testo.TrimStart([char]0xFEFF)
    if ([string]::IsNullOrWhiteSpace($testo)) {
        Scrivi-Errore "Il file resoconto.txt e' vuoto. Premi prima 'Crea resoconto per AI'."
        return
    }

    # 2. Legge la chiave API
    $script:uscitaErrore = ""
    $chiave = Leggi-Chiave -DaParametro $ApiKey
    if ([string]::IsNullOrWhiteSpace($chiave)) {
        $m = "Chiave API mancante. Salvala nel file 'gemini api.txt' nella cartella del programma (dentro solo la chiave, presa da Google AI Studio)."
        if ($script:uscitaErrore) { $m = ($script:uscitaErrore.Trim() + " " + $m) }
        Scrivi-Errore $m
        return
    }

    # 3. Prepara la richiesta
    $payload = @{
        system_instruction = @{ parts = @(@{ text = $promptSistema }) }
        contents           = @(@{ role = "user"; parts = @(@{ text = "Ecco il resoconto da analizzare:`n`n" + $testo }) })
        generationConfig   = @{ temperature = 0.2; maxOutputTokens = 2048 }
    }
    $json = $payload | ConvertTo-Json -Depth 10
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)

    # 4. Sceglie il modello e invia
    # Tempo massimo totale: 120 secondi. Ogni tentativo: al massimo 45 secondi.
    # Su 503/500 veloce riprova lo stesso modello una volta, poi passa al successivo.
    # Se un modello non risponde entro il tempo, passa subito al successivo.
    $tempoMassimo = 120
    $inizio = Get-Date
    $candidati = @(Get-ModelliCandidati -Chiave $chiave -Richiesto $Modello | Select-Object -First 4)
    $risposta = $null
    $modelloUsato = ""
    $ultimoErrore = ""
    foreach ($mod in $candidati) {
        if (((Get-Date) - $inizio).TotalSeconds -ge $tempoMassimo) { break }
        $uri = "https://generativelanguage.googleapis.com/v1beta/models/" + $mod + ":generateContent"
        $tentativi = 2
        for ($t = 1; $t -le $tentativi; $t++) {
            $rimasto = $tempoMassimo - ((Get-Date) - $inizio).TotalSeconds
            if ($rimasto -lt 10) { break }
            $attesaMax = [int][Math]::Min(45, $rimasto)
            Write-Output ("#IA-STATO|Provo il modello " + $mod + " (tentativo " + $t + " di " + $tentativi + ")")
            $cronometro = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $risposta = Invoke-RestMethod -Method Post -Uri $uri -Headers @{ "x-goog-api-key" = $chiave } -ContentType "application/json" -Body $bytes -TimeoutSec $attesaMax
                $modelloUsato = $mod
                break
            } catch {
                $codice = 0
                try { $codice = [int]$_.Exception.Response.StatusCode } catch { $codice = 0 }
                $msg = Testo-ErroreHttp $_
                $ultimoErrore = $msg
                if ($codice -eq 400 -or $codice -eq 401 -or $codice -eq 403) {
                    Scrivi-Errore $msg
                    return
                }
                if ($codice -eq 404 -or $codice -eq 429) { break }
                # Errore di rete o tempo scaduto: inutile riprovare lo stesso modello.
                if ($cronometro.Elapsed.TotalSeconds -ge 15) { break }
                if ($t -lt $tentativi) {
                    Start-Sleep -Seconds 3
                    continue
                }
                break
            }
        }
        if ($null -ne $risposta) { break }
    }
    if ($null -eq $risposta) {
        if ([string]::IsNullOrWhiteSpace($ultimoErrore)) { $ultimoErrore = "nessun modello Gemini disponibile" }
        Scrivi-Errore ("Invio non riuscito dopo aver provato piu' modelli. " + $ultimoErrore)
        return
    }

    # 5. Estrae il testo della risposta
    $testoRisposta = ""
    $finish = ""
    $cand = @($risposta.candidates)
    if ($cand.Count -gt 0) {
        $finish = [string]$cand[0].finishReason
        foreach ($p in @($cand[0].content.parts)) {
            if ($null -eq $p) { continue }
            if ($null -ne $p.thought -and $p.thought -eq $true) { continue }
            if ($null -ne $p.text) { $testoRisposta += [string]$p.text }
        }
    }
    if ([string]::IsNullOrWhiteSpace($testoRisposta)) {
        $blocco = ""
        try { $blocco = [string]$risposta.promptFeedback.blockReason } catch { $blocco = "" }
        if (-not [string]::IsNullOrWhiteSpace($blocco)) {
            Scrivi-Errore ("La richiesta e' stata bloccata dai filtri di sicurezza di Gemini (motivo: " + $blocco + ").")
        } elseif ($finish) {
            Scrivi-Errore ("Gemini non ha prodotto testo (motivo: " + $finish + "). Riprova.")
        } else {
            Scrivi-Errore "Gemini ha restituito una risposta vuota. Riprova."
        }
        return
    }

    # 6. Scrive l'uscita per l'interfaccia
    $b64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($testoRisposta))
    Write-Output ("#IA-META|" + $modelloUsato + "|" + (Get-Date -Format "dd/MM/yyyy HH:mm"))
    Write-Output ("#IA-TESTO|" + $b64)
    if ($finish -eq "MAX_TOKENS") {
        Write-Output "#IA-NOTA|La risposta e' stata interrotta perche' troppo lunga: chiedi di riassumere."
    }

} catch {
    $msg = ""
    try { $msg = Testo-ErroreHttp $_ } catch { $msg = "" }
    if ([string]::IsNullOrWhiteSpace($msg)) {
        try { $msg = [string]$_.Exception.Message } catch { $msg = "" }
    }
    Scrivi-Errore ("Errore imprevisto durante l'invio: " + $msg)
}
