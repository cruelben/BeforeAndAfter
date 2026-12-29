# ============================================================
# CREA RESOCONTO - prepara un file di testo per un'AI
# ------------------------------------------------------------
# Prende il report di confronto (confronto_*.md) e scrive
# 'resoconto.txt' nella cartella del programma.
#
# Il file contiene:
#   PARTE 1 - istruzioni per l'AI (prompt di sistema)
#   PARTE 2 - riepilogo in parole semplici
#   PARTE 3 - report tecnico completo
#
# Solo lettura: non modifica il sistema.
#
# Parametri:
#   -Report   nome del report da usare (facoltativo)
#   -Uscita   nome del file da creare (default resoconto.txt)
# ============================================================

param(
    [string]$Report = "",
    [string]$Uscita = "resoconto.txt"
)

$ErrorActionPreference = "Stop"

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$photoDir = Join-Path $scriptDir "fotografie"

# 1. Trova il report da usare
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

$reportLines = @(Get-Content -LiteralPath $targetFile.FullName -Encoding UTF8)

# 2. Estrai i dati principali del report
$prima = ""
$dopo = ""
$intervallo = ""
$admin = ""
$aree = @()
$attenzioni = @()
$inBreve = $false
$inPrime = $false

foreach ($line in $reportLines) {
    $t = $line.Trim()

    if ($t -match '^\-\s*\*\*Fotografia PRIMA\*\*:\s*(.+)$') { $prima = $Matches[1].Trim(); continue }
    if ($t -match '^\-\s*\*\*Fotografia DOPO\*\*:\s*(.+)$') { $dopo = $Matches[1].Trim(); continue }
    if ($t -match '^\-\s*\*\*Intervallo tra le due fotografie\*\*:\s*(.+)$') { $intervallo = $Matches[1].Trim(); continue }
    if ($t -match '^\-\s*\*\*Esecuzione come amministratore\*\*:\s*(.+)$') { $admin = $Matches[1].Trim(); continue }

    if ($t -eq "## In breve") { $inBreve = $true; $inPrime = $false; continue }
    if ($t -eq "## Da guardare per prime") { $inBreve = $false; $inPrime = $true; continue }
    if ($t.StartsWith("## ")) { $inBreve = $false; $inPrime = $false; continue }

    if ($inBreve -and $t.StartsWith("|")) {
        if ($t -match '^\|[\s\-\:\|]+\|$') { continue }
        $celle = @($t.Trim("|") -split '\|' | ForEach-Object { $_.Trim() })
        if ($celle.Count -ge 4 -and $celle[0] -ne "Sezione") {
            $aree += [PSCustomObject]@{
                Nome       = $celle[0]
                Nuovi      = $celle[1]
                Rimossi    = $celle[2]
                Modificati = $celle[3]
            }
        }
        continue
    }

    if ($inPrime -and $t.StartsWith("- ")) { $attenzioni += $t.Substring(2) }
}

# 3. Componi il testo
$righe = New-Object System.Collections.ArrayList

function Add-R {
    param([string]$Testo = "")
    [void]$righe.Add($Testo)
}

Add-R "================================================================"
Add-R " RESOCONTO TECNICO PER UN'INTELLIGENZA ARTIFICIALE"
Add-R "================================================================"
Add-R ""
Add-R ("Generato il : {0}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"))
Add-R ("Report usato: {0}" -f $targetFile.Name)
Add-R ("Cartella    : {0}" -f $scriptDir)
Add-R ""
Add-R "Questo file si legge dall'inizio alla fine. Contiene tre parti:"
Add-R "  PARTE 1 - istruzioni per l'AI (prompt di sistema)"
Add-R "  PARTE 2 - riepilogo del confronto in parole semplici"
Add-R "  PARTE 3 - report tecnico completo, generato dal programma"
Add-R ""
Add-R ""
Add-R "----------------------------------------------------------------"
Add-R " PARTE 1 - ISTRUZIONI PER L'AI (PROMPT DI SISTEMA)"
Add-R "----------------------------------------------------------------"
Add-R ""
Add-R "Sei un analista di sicurezza informatica. Stai leggendo il file"
Add-R "'resoconto.txt' prodotto da 'Stato Sistema', una utility Windows"
Add-R "in SOLA LETTURA. La utility scatta due fotografie dello stato del"
Add-R "computer in momenti diversi e le confronta. Ogni fotografia"
Add-R "contiene questi dati, raccolti senza modificare il sistema:"
Add-R ""
Add-R "  - processi in esecuzione (nome, PID, percorso, firma digitale, publisher, riga di comando)"
Add-R "  - connessioni TCP esterne (programma, indirizzo remoto, porta locale e remota)"
Add-R "  - porte in ascolto TCP e UDP (protocollo, indirizzo, porta, programma)"
Add-R "  - servizi di Windows (nome, stato, avvio)"
Add-R "  - attivita' pianificate"
Add-R "  - programmi all'avvio automatico"
Add-R "  - chiavi di registro sorvegliate"
Add-R "  - regole del firewall consentite e legate a un programma"
Add-R "  - estensioni del browser"
Add-R "  - tracce di esecuzione (Prefetch, UserAssist, amcache)"
Add-R "  - eventi di Microsoft Defender"
Add-R ""
Add-R "Cosa devi fare:"
Add-R ""
Add-R "1. Leggi la PARTE 2, poi la PARTE 3. La PARTE 3 e' la fonte dei dati:"
Add-R "   tabelle con le colonne Nuovi, Rimossi, Modificati per ogni area."
Add-R ""
Add-R "2. Considera come cambiamenti SOLO le righe delle sezioni"
Add-R "   'Nuovi', 'Rimossi' e 'Modificati'. Le sezioni"
Add-R "   'Ancora presenti...' NON sono cambiamenti: sono elementi che"
Add-R "   c'erano gia' prima della seconda fotografia. Nominali a parte."
Add-R ""
Add-R "3. Per ogni cambiamento scrivi, in parole semplici:"
Add-R "   - cosa e' cambiato;"
Add-R "   - se e' normale o no, e perche';"
Add-R "   - quanto e' grave: nullo, basso, medio o alto."
Add-R ""
Add-R "4. Verifica i programmi nuovi o sospetti. Per ogni processo nuovo,"
Add-R "   senza firma valida, oppure in cartelle come Temp, Download o"
Add-R "   AppData, fai queste verifiche e cita la fonte:"
Add-R "   - cerca nome e percorso su VirusTotal: https://www.virustotal.com"
Add-R "   - cerca il nome del processo sul web per capire a quale"
Add-R "     programma appartiene e se e' noto;"
Add-R "   - cerca l'indirizzo IP o il dominio delle connessioni nuove;"
Add-R "   - il report NON contiene l'hash SHA-256: se serve, chiedilo"
Add-R "     all'utente (si calcola con: Get-FileHash -Algorithm SHA256 -Path <file>)."
Add-R "   Se un dato manca, scrivi che manca. Non inventare valori."
Add-R ""
Add-R "   Nota: se nella cartella fotografie esiste un file"
Add-R "   virustotal-risultati_*.json (creato dal pulsante 'Verifica su"
Add-R "   VirusTotal'), quello contiene risultati REALI di VirusTotal"
Add-R "   (hash, numero di motori che rilevano il file, link al report):"
Add-R "   usa quei dati al posto di una tua stima. Segnala che mancano"
Add-R "   solo se quel file non c'e'."
Add-R ""
Add-R "5. Se trovi un elemento pericoloso, spiega come riparare, in"
Add-R "   passaggi semplici e nell'ordine giusto:"
Add-R "   - disinstallare o spostare il programma;"
Add-R "   - fermare e disattivare il servizio, l'attivita' pianificata o"
Add-R "     la voce di avvio automatico;"
Add-R "   - chiudere la porta o togliere la regola del firewall;"
Add-R "   - controllare con Microsoft Defender;"
Add-R "   - se serve, cambiare le password e avvisare l'utente."
Add-R ""
Add-R "6. Chiudi con un verdetto chiaro: 'tutto nella norma',"
Add-R "   'da controllare' oppure 'possibile infezione'. Aggiungi le tre"
Add-R "   azioni piu' utili, in ordine di importanza."
Add-R ""
Add-R "7. Scrivi in italiano semplice. Spiega ogni termine tecnico la"
Add-R "   prima volta che lo usi. Non dire 'sicuramente innocuo': indica"
Add-R "   sempre il livello di dubbio che hai."
Add-R ""
Add-R "Limiti dei dati, da tenere presenti:"
Add-R ""
Add-R "  - Le fotografie sono due istanti: le connessioni molto brevi"
Add-R "    possono non comparire in nessuna delle due."
Add-R "  - Il verdetto 'DA VERIFICARE' e 'SOSPETTO' e' automatico e si basa"
Add-R "    sul percorso e sulla firma digitale. Non e' una prova di infezione."
Add-R "  - Il verdetto 'OK' significa firma valida e publisher noto, non"
Add-R "    'innocuo al 100%'. Anche un programma noto puo' essere infetto"
Add-R "    o compromesso."
Add-R "  - Il verdetto 'N/D' significa che il controllo non era possibile."
Add-R "  - Se l'esecuzione NON era da amministratore, alcuni dati possono"
Add-R "    mancare (Prefetch, eventi Defender, cartelle protette)."
Add-R ""
Add-R ""
Add-R "----------------------------------------------------------------"
Add-R " PARTE 2 - RIEPILOGO IN PAROLE SEMPLICI"
Add-R "----------------------------------------------------------------"
Add-R ""
if ($prima) { Add-R ("Fotografia PRIMA : " + $prima) }
if ($dopo) { Add-R ("Fotografia DOPO  : " + $dopo) }
if ($intervallo) { Add-R ("Intervallo       : " + $intervallo) }
if ($admin) { Add-R ("Amministratore   : " + $admin) }
Add-R ""
Add-R "Cambiamenti per area (nuovi / rimossi / modificati):"
if ($aree.Count -eq 0) {
    Add-R "  nessun dato di riepilogo trovato nel report"
} else {
    foreach ($a in $aree) {
        Add-R ("  - {0}: {1} / {2} / {3}" -f $a.Nome, $a.Nuovi, $a.Rimossi, $a.Modificati)
    }
}
Add-R ""
Add-R ("Voci da guardare per prime: {0}" -f $attenzioni.Count)
foreach ($v in $attenzioni) {
    Add-R ("  - " + $v)
}
Add-R ""
Add-R ""
Add-R "----------------------------------------------------------------"
Add-R " PARTE 3 - REPORT TECNICO COMPLETO"
Add-R "----------------------------------------------------------------"
Add-R ""
Add-R ("File: " + $targetFile.Name)
Add-R ""
foreach ($line in $reportLines) { Add-R $line }

# 4. Scrivi il file
$outPath = $Uscita
if (-not [System.IO.Path]::IsPathRooted($outPath)) { $outPath = Join-Path $scriptDir $outPath }

$testo = ($righe -join [Environment]::NewLine) + [Environment]::NewLine
[System.IO.File]::WriteAllText($outPath, $testo, (New-Object System.Text.UTF8Encoding($true)))

Write-Host ("Resoconto creato: " + $outPath)
Write-Host ("Righe: {0}" -f $righe.Count)