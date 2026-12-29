# ============================================================
# SPIEGA CONFRONTO - legge un report confronto_*.md e lo
# traduce in parole semplici.
#
# Parametri:
#   -File        report specifico (facoltativo)
#   -Automatico  nessuna domanda, mostra solo l'esito (uso da GUI)
#   -Dettagli    mostra anche i dettagli tecnici
#   -Riepilogo   output leggibile dal programma (righe con #)
# ============================================================

param(
    [string]$File = "",
    [switch]$Automatico,
    [switch]$Dettagli,
    [switch]$Riepilogo
)

$ErrorActionPreference = "SilentlyContinue"
$OutputEncoding = [System.Text.Encoding]::UTF8

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$photoDir = Join-Path $scriptDir "fotografie"

if (-not (Test-Path -LiteralPath $photoDir)) {
    Write-Host "Cartella 'fotografie' non trovata in: $scriptDir" -ForegroundColor Red
    exit 1
}

# ------------------------------------------------------------
# Nomi brevi e comprensibili per le aree
# ------------------------------------------------------------

function Converti-NomeArea {
    param([string]$Nome)

    switch -Wildcard ($Nome) {
        'Connessioni TCP esterne' { return 'Collegamenti a Internet' }
        'Porte in ascolto*'       { return 'Porte in ascolto' }
        'Processi*'               { return 'Programmi in esecuzione' }
        'Servizi di Windows*'     { return 'Servizi di Windows' }
        "Attivita' pianificate*"  { return "Attivita' pianificate" }
        'Avvio automatico*'       { return "Programmi all'avvio" }
        'Registro di sistema*'    { return 'Registro di sistema' }
        'Regole del firewall*'    { return 'Regole del firewall' }
        'Estensioni del browser*' { return 'Estensioni del browser' }
        'Tracce di esecuzione*'   { return 'Tracce di esecuzione' }
        default                   { return $Nome }
    }
}

function Con-Plurale {
    param([int]$N, [string]$Singolare, [string]$Plurale)

    if ($N -eq 1) { return "1 $Singolare" }
    return "$N $Plurale"
}

function Converti-FraseBreve {
    param([string]$Sezione, [string]$Tipo, $Dati)

    $rimosso = ($Tipo -like 'Rimossi*')

    if ($Sezione -like 'Connessioni*') {
        $proc = [string]$Dati['Processo']
        $ip = [string]$Dati['Indirizzo remoto']
        $porta = [string]$Dati['Porta remota']
        if ($proc -eq "") { $proc = "un programma" }
        if ($rimosso) { return "Il programma $proc non e' piu' collegato a $ip" }
        return "Il programma $proc si e' collegato a $ip (porta $porta)"
    }
    if ($Sezione -like 'Porte in ascolto*') {
        $porta = [string]$Dati['Porta']
        $proto = [string]$Dati['Protocollo']
        $proc = [string]$Dati['Processo']
        $perc = [string]$Dati['Percorso']
        if ($rimosso) { return "La porta $proto $porta non e' piu' in ascolto" }
        if ($perc -and $perc -ne "N/A") { return "Si e' aperta la porta $proto $porta ($proc) [$perc]" }
        return "Si e' aperta la porta $proto $porta (programma $proc)"
    }
    if ($Sezione -like 'Processi*') {
        $nome = [string]$Dati['Nome']
        $perc = [string]$Dati['Percorso']
        if ($rimosso) { return "Si e' chiuso il programma $nome" }
        if ($perc -and $perc -ne "N/A") { return "Si e' avviato il programma $nome [$perc]" }
        return "Si e' avviato il programma $nome"
    }
    if ($Sezione -like 'Servizi di Windows*') {
        return "Servizio $($Dati['Identificativo']): $($Dati['Campo']) da '$($Dati['Prima'])' a '$($Dati['Dopo'])'"
    }
    if ($Sezione -like 'Estensioni*') {
        return "Estensione del browser cambiata"
    }
    return "Cambio in $(Converti-NomeArea $Sezione)"
}

# 1. Selezione / generazione del confronto (sempre la foto piu' vecchia vs la piu' recente)
$targetFile = $null
if (-not [string]::IsNullOrWhiteSpace($File)) {
    if (Test-Path -LiteralPath $File) {
        $targetFile = Get-Item -LiteralPath $File
    } elseif (Test-Path -LiteralPath (Join-Path $photoDir $File)) {
        $targetFile = Get-Item -LiteralPath (Join-Path $photoDir $File)
    }
}

if (-not $targetFile) {
    $fotoJson = Get-ChildItem -Path $photoDir -Filter "foto_*.json" | Sort-Object LastWriteTime
    $statoScript = Join-Path $scriptDir "stato-sistema.ps1"

    if ($fotoJson -and $fotoJson.Count -ge 2 -and (Test-Path -LiteralPath $statoScript)) {
        $piuVecchia = $fotoJson[0]
        $piuRecente = $fotoJson[-1]
        if ($Riepilogo) {
            Write-Host "#MESSAGGIO|Confronto in corso..."
        } else {
            Write-Host "Confronto in corso: $($piuVecchia.Name) (piu' vecchia) -> $($piuRecente.Name) (piu' recente)..." -ForegroundColor DarkGray
        }
        & $statoScript -Azione "confronta" -Prima $piuVecchia.Name -Dopo $piuRecente.Name | Out-Null
    }

    $files = Get-ChildItem -Path $photoDir -Filter "confronto_*.md" | Sort-Object LastWriteTime -Descending
    if (-not $files -or $files.Count -eq 0) {
        if ($Riepilogo) {
            Write-Host "#VERDETTO|attenzione|Manca il confronto"
            Write-Host "#MESSAGGIO|Servono almeno due fotografie. Scatta una fotografia, cambia qualcosa, poi scatta di nuovo."
        } else {
            Write-Host "Nessun file di confronto (confronto_*.md) trovato nella cartella 'fotografie'." -ForegroundColor Yellow
        }
        exit 0
    }
    $targetFile = $files[0]
}

$lines = Get-Content -LiteralPath $targetFile.FullName -Encoding UTF8

# 2. Estrazione metadati principali
$primaInfo = ""
$dopoInfo = ""
$intervallo = ""

foreach ($line in $lines) {
    if ($line -match '^\-\s*\*\*Fotografia PRIMA\*\*:\s*(.+)$') { $primaInfo = $Matches[1].Trim() }
    elseif ($line -match '^\-\s*\*\*Fotografia DOPO\*\*:\s*(.+)$') { $dopoInfo = $Matches[1].Trim() }
    elseif ($line -match '^\-\s*\*\*Intervallo tra le due fotografie\*\*:\s*(.+)$') { $intervallo = $Matches[1].Trim() }
}

# 3. Parsing delle sezioni e delle tabelle
$inBreve = @()
$currentSection = ""
$currentSubSection = ""
$tableHeaders = @()
$readingTable = $false

$changesBySection = [ordered]@{}

for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i].Trim()

    if ($line -match '^##\s+(.+)$') {
        $currentSection = $Matches[1].Trim()
        $currentSubSection = ""
        $readingTable = $false
        $tableHeaders = @()
        continue
    }

    if ($line -match '^###\s+(.+)$') {
        $currentSubSection = $Matches[1].Trim()
        $readingTable = $false
        $tableHeaders = @()
        continue
    }

    if ($line.StartsWith("|") -and $line.EndsWith("|")) {
        # Salta la riga separatrice |---|---|
        if ($line -match '^\|[\s\-\:\|]+\|$') {
            continue
        }

        $cells = ($line.Trim('|') -split '(?<!\\)\|') | ForEach-Object { ($_.Trim() -replace '\\\|', '|') }

        if (-not $readingTable) {
            $tableHeaders = $cells
            $readingTable = $true
            continue
        }

        # Costruisci oggetto riga
        $row = [ordered]@{}
        for ($c = 0; $c -lt $tableHeaders.Count; $c++) {
            $val = if ($c -lt $cells.Count) { $cells[$c] } else { "" }
            $row[$tableHeaders[$c]] = $val
        }

        if ($currentSection -eq "In breve") {
            $inBreve += $row
        } elseif ($currentSection -ne "" -and $currentSubSection -ne "") {
            if (-not $changesBySection.Contains($currentSection)) {
                $changesBySection[$currentSection] = @()
            }
            $changesBySection[$currentSection] += [PSCustomObject]@{
                Tipo = $currentSubSection
                Dati = $row
            }
        }
    } else {
        $readingTable = $false
        $tableHeaders = @()
    }
}

# 4. Riepilogo delle aree
$aree = @()
$sezioniIdentiche = @()

foreach ($b in $inBreve) {
    $sez = [string]$b["Sezione"]
    $n = [int]$b["Nuovi"]
    $r = [int]$b["Rimossi"]
    $m = [int]$b["Modificati"]
    if (($n + $r + $m) -gt 0) {
        $aree += [PSCustomObject]@{
            Sezione   = $sez
            Nome      = (Converti-NomeArea $sez)
            Nuovi     = $n
            Rimossi   = $r
            Modificati = $m
        }
    } else {
        $sezioniIdentiche += $sez
    }
}

# 5. Voci da controllare (solo cambi veri e deduplicati, mai 'Rimossi' o 'Ancora presenti')
$vociSospette = @()
$vociDaVerificare = @()
$vociGiaNote = 0
$connRaggruppate = [ordered]@{}

foreach ($sez in $changesBySection.Keys) {
    foreach ($item in $changesBySection[$sez]) {
        $d = $item.Dati
        if (-not $d.Contains("Verdetto")) { continue }
        $verdetto = [string]$d["Verdetto"]
        if ($verdetto -eq "") { continue }

        if ($item.Tipo -like 'Ancora presenti*') {
            if ($verdetto -like 'SOSPETTO*' -or $verdetto -like 'DA VERIFICARE*') { $vociGiaNote++ }
            continue
        }
        if ($item.Tipo -like 'Rimossi*') { continue }
        if ($verdetto -notlike 'SOSPETTO*' -and $verdetto -notlike 'DA VERIFICARE*') { continue }

        if ($sez -like 'Connessioni*') {
            $proc = [string]$d['Processo']
            if ($proc -eq "") { $proc = "un programma" }
            $perc = [string]$d['Percorso']
            $livello = if ($verdetto -like 'SOSPETTO*') { "SOSPETTO" } else { "DA VERIFICARE" }
            $gk = ("{0}|{1}|{2}" -f $proc.ToLowerInvariant(), $perc.ToLowerInvariant(), $livello)
            if (-not $connRaggruppate.Contains($gk)) {
                $connRaggruppate[$gk] = [PSCustomObject]@{
                    Sezione = $sez
                    Livello = $livello
                    Proc    = $proc
                    Perc    = $perc
                    IpPrima = [string]$d['Indirizzo remoto']
                    Porta   = [string]$d['Porta remota']
                    Count   = 0
                }
            }
            $connRaggruppate[$gk].Count++
            continue
        }

        $voce = [PSCustomObject]@{
            Sezione = $sez
            Tipo    = $item.Tipo
            Dati    = $d
            Frase   = (Converti-FraseBreve -Sezione $sez -Tipo $item.Tipo -Dati $d)
        }

        if ($verdetto -like 'SOSPETTO*') {
            $vociSospette += $voce
        } elseif ($verdetto -like 'DA VERIFICARE*') {
            $vociDaVerificare += $voce
        }
    }
}

foreach ($gk in $connRaggruppate.Keys) {
    $g = $connRaggruppate[$gk]
    $suffPerc = if ($g.Perc -and $g.Perc -ne "N/A") { " [$($g.Perc)]" } else { "" }
    $frase = if ($g.Count -eq 1) {
        "Il programma $($g.Proc) si e' collegato a $($g.IpPrima) (porta $($g.Porta))$suffPerc"
    } else {
        "Il programma $($g.Proc) si e' collegato a $($g.Count) indirizzi esterni (es. $($g.IpPrima):$($g.Porta))$suffPerc"
    }
    $voce = [PSCustomObject]@{
        Sezione = $g.Sezione
        Tipo    = "Nuovi"
        Dati    = $null
        Frase   = $frase
    }
    if ($g.Livello -eq "SOSPETTO") { $vociSospette += $voce }
    else { $vociDaVerificare += $voce }
}

# 6. Righe dei dettagli tecnici (calcolate una volta sola)
$script:righeDettaglio = New-Object System.Collections.ArrayList

function Add-Det {
    param([string]$Testo = "", [string]$Colore = "Gray")

    if ([string]::IsNullOrWhiteSpace($Testo)) { [void]$script:righeDettaglio.Add("") }
    else { [void]$script:righeDettaglio.Add(("{0}|{1}" -f $Colore, $Testo)) }
}

if ($aree.Count -gt 0) {
    Add-Det ""
    Add-Det "IN SINTESI:" "Yellow"
    foreach ($a in $aree) {
        Add-Det ("  - {0}: {1}, {2}, {3}" -f $a.Nome, (Con-Plurale $a.Nuovi 'nuovo' 'nuovi'), (Con-Plurale $a.Rimossi 'rimosso' 'rimossi'), (Con-Plurale $a.Modificati 'modificato' 'modificati'))
    }
    if ($sezioniIdentiche.Count -gt 0) {
        Add-Det ("Tutto il resto ({0} aree) e' rimasto IDENTICO." -f $sezioniIdentiche.Count) "DarkGray"
    }

    Add-Det ""
    Add-Det "DETTAGLI TECNICI:" "Yellow"
    Add-Det "------------------------------------------------------------"

    foreach ($sez in $changesBySection.Keys) {
        Add-Det ""
        Add-Det "[$sez]" "Cyan"

        foreach ($item in $changesBySection[$sez]) {
            $tipo = $item.Tipo
            $d = $item.Dati

            $verdetto = ""
            if ($d.Contains("Verdetto") -and $d["Verdetto"]) {
                $v = $d["Verdetto"]
                if ($v -eq "SOSPETTO") { $verdetto = " [ATTENZIONE: SOSPETTO]" }
                elseif ($v -like "DA VERIFICARE*") { $verdetto = " [DA VERIFICARE]" }
                elseif ($v -eq "OK") { $verdetto = " [OK - sicuro]" }
                elseif ($v -eq "N/D") { $verdetto = " [non valutabile]" }
            }

            if ($sez -like "Connessioni*") {
                $proc = $d["Processo"]
                $ip = $d["Indirizzo remoto"]
                $porta = $d["Porta remota"]
                if ($tipo -like "Nuovi*") {
                    Add-Det ("  + NUOVA CONNESSIONE: Il programma '{0}' si e' collegato a {1} (porta {2}).{3}" -f $proc, $ip, $porta, $verdetto) "Green"
                } elseif ($tipo -like "Rimossi*") {
                    Add-Det ("  - CONNESSIONE CHIUSA: Il programma '{0}' ha chiuso il collegamento con {1} (porta {2}).{3}" -f $proc, $ip, $porta, $verdetto) "Gray"
                } else {
                    Add-Det ("  ~ {0}: '{1}' verso {2} (porta {3}).{4}" -f $tipo, $proc, $ip, $porta, $verdetto) "Magenta"
                }
            }
            elseif ($sez -like "Porte in ascolto*") {
                if ($tipo -like "Nuovi*") {
                    Add-Det ("  + NUOVA PORTA APERTA: {0} porta {1} ({2}) aperta da '{3}'.{4}" -f $d['Protocollo'], $d['Porta'], $d['Indirizzo'], $d['Processo'], $verdetto) "Green"
                } elseif ($tipo -like "Rimossi*") {
                    Add-Det ("  - PORTA CHIUSA: La porta {0} {1} ({2}) non e' piu' in ascolto.{3}" -f $d['Protocollo'], $d['Porta'], $d['Indirizzo'], $verdetto) "Gray"
                } elseif ($tipo -like "Modificati*") {
                    Add-Det ("  ~ PORTA CAMBIATA ({0}): Il campo '{1}' e' passato da '{2}' a '{3}'." -f $d['Identificativo'], $d['Campo'], $d['Prima'], $d['Dopo']) "Magenta"
                } else {
                    Add-Det ("  ~ PORTA ({0}): {1} porta {2} - {3}.{4}" -f $tipo, $d['Protocollo'], $d['Porta'], $d['Processo'], $verdetto) "Magenta"
                }
            }
            elseif ($sez -like "Servizi di Windows*") {
                if ($tipo -like "Nuovi*") {
                    Add-Det ("  + NUOVO SERVIZIO: '{0}' ({1}).{2}" -f $d['Nome'], $d['Stato'], $verdetto) "Green"
                } elseif ($tipo -like "Rimossi*") {
                    Add-Det ("  - SERVIZIO RIMOSSO: '{0}'.{1}" -f $d['Nome'], $verdetto) "Gray"
                } elseif ($tipo -like "Modificati*") {
                    $statoPrima = $d['Prima']
                    $statoDopo = $d['Dopo']
                    $spiegazioneStato = ""
                    if ($d['Campo'] -eq "Stato") {
                        if ($statoPrima -eq "Stopped" -and $statoDopo -eq "Running") { $spiegazioneStato = " (si e' avviato)" }
                        elseif ($statoPrima -eq "Running" -and $statoDopo -eq "Stopped") { $spiegazioneStato = " (si e' fermato)" }
                    }
                    Add-Det ("  ~ SERVIZIO '{0}': {1} cambiato da '{2}' a '{3}'{4}." -f $d['Identificativo'], $d['Campo'], $statoPrima, $statoDopo, $spiegazioneStato) "Magenta"
                }
            }
            else {
                # Generico per tutte le altre sezioni (Processi, Avvio automatico, Estensioni, ecc.)
                $riassunto = ($d.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ", "
                if ($tipo -like "Nuovi*") {
                    Add-Det ("  + AGGIUNTO ($tipo): $riassunto") "Green"
                } elseif ($tipo -like "Rimossi*") {
                    Add-Det ("  - RIMOSSO ($tipo): $riassunto") "Gray"
                } elseif ($tipo -like "Modificati*") {
                    Add-Det ("  ~ MODIFICATO ($tipo): $riassunto") "Magenta"
                } else {
                    Add-Det ("  ~ $tipo : $riassunto") "Magenta"
                }
            }
        }
    }
    Add-Det ""
    Add-Det "============================================================" "Cyan"
}

# 7. Output per il programma (righe con #)
if ($Riepilogo) {
    if ($primaInfo -or $dopoInfo) { Write-Host ("#FOTO|{0}|{1}" -f $primaInfo, $dopoInfo) }
    if ($intervallo) { Write-Host ("#INTERVALLO|{0}" -f $intervallo) }
    Write-Host ("#FILE|{0}" -f $targetFile.Name)

    if ($aree.Count -eq 0) {
        Write-Host "#VERDETTO|ok|Non e' cambiato proprio nulla"
    } elseif ($vociSospette.Count -gt 0) {
        Write-Host ("#VERDETTO|pericolo|ATTENZIONE: {0} elementi sospetti" -f $vociSospette.Count)
    } elseif ($vociDaVerificare.Count -gt 0) {
        Write-Host ("#VERDETTO|attenzione|Da controllare: {0} novita'" -f $vociDaVerificare.Count)
    } else {
        Write-Host "#VERDETTO|ok|Tutto nella norma"
    }

    foreach ($v in ($vociSospette + $vociDaVerificare)) {
        Write-Host ("#ATTENZIONE|{0}" -f $v.Frase)
    }

    foreach ($a in $aree) {
        Write-Host ("#AREA|{0}|{1}|{2}|{3}" -f $a.Nome, $a.Nuovi, $a.Rimossi, $a.Modificati)
    }

    Write-Host ("#IDENTICHE|{0}" -f $sezioniIdentiche.Count)
    Write-Host ("#GIANOTE|{0}" -f $vociGiaNote)

    if ($Dettagli -and $script:righeDettaglio.Count -gt 0) {
        Write-Host "#DETTAGLI-INIZIO"
        foreach ($r in $script:righeDettaglio) { Write-Host ("#D|{0}" -f $r) }
        Write-Host "#DETTAGLI-FINE"
    }
    exit 0
}

# 8. Output per la console
Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  SPIEGAZIONE SEMPLICE DEL CONFRONTO" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "File letto : $($targetFile.Name)"
if ($intervallo) { Write-Host "Intervallo : $intervallo" }
Write-Host ""

if ($aree.Count -eq 0) {
    Write-Host "ESITO: Proprio nulla e' cambiato rispetto alla prima fotografia." -ForegroundColor Green
    Write-Host ""
    exit 0
}

if ($vociSospette.Count -gt 0 -or $vociDaVerificare.Count -gt 0) {
    Write-Host "ATTENZIONE: Rilevati elementi da controllare!" -ForegroundColor Red
    if ($vociSospette.Count -gt 0) { Write-Host ("  - Elementi SOSPETTI      : {0}" -f $vociSospette.Count) -ForegroundColor Red }
    if ($vociDaVerificare.Count -gt 0) { Write-Host ("  - Elementi DA VERIFICARE : {0}" -f $vociDaVerificare.Count) -ForegroundColor Yellow }
    Write-Host ""
    foreach ($v in ($vociSospette + $vociDaVerificare)) {
        Write-Host ("  ! " + $v.Frase) -ForegroundColor Yellow
    }
} else {
    Write-Host "ESITO: Nulla di pericoloso e' variato nella nuova configurazione." -ForegroundColor Green
    Write-Host ("(Sono avvenuti solo normali cambiamenti di sistema in {0} aree.)" -f $aree.Count) -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "Cambiamenti per area:" -ForegroundColor Cyan
foreach ($a in $aree) {
    Write-Host ("  - {0}: {1}, {2}, {3}" -f $a.Nome, (Con-Plurale $a.Nuovi 'nuovo' 'nuovi'), (Con-Plurale $a.Rimossi 'rimosso' 'rimossi'), (Con-Plurale $a.Modificati 'modificato' 'modificati'))
}
if ($sezioniIdentiche.Count -gt 0) {
    Write-Host ("Le altre {0} aree sono rimaste identiche." -f $sezioniIdentiche.Count) -ForegroundColor DarkGray
}

if (-not $Automatico) {
    Write-Host ""
    $mostraDettagli = Read-Host "Premi 'V' + INVIO per visualizzare i dettagli tecnici, oppure solo INVIO per uscire"
    if ($mostraDettagli -notmatch '^[Vv]') {
        exit 0
    }
} elseif (-not $Dettagli) {
    exit 0
}

foreach ($r in $script:righeDettaglio) {
    if ($r -eq "") { Write-Host ""; continue }
    $pos = $r.IndexOf("|")
    $colore = $r.Substring(0, $pos)
    $testo = $r.Substring($pos + 1)
    Write-Host $testo -ForegroundColor $colore
}
