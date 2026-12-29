# ============================================================
# STATO SISTEMA - fotografa e confronta
# ------------------------------------------------------------
# Uso (avvio normale: avvia.bat, che apre interfaccia.ps1):
#   stato-sistema.ps1                                     menu
#   stato-sistema.ps1 -Azione fotografa [-Nome etichetta]
#   stato-sistema.ps1 -Azione confronta [-Prima foto] [-Dopo foto]
#   stato-sistema.ps1 -Azione elenco
#
# -Prima / -Dopo accettano: il numero della foto nell'elenco,
# il nome del file dentro la cartella "fotografie" o un percorso.
#
# Le fotografie (JSON + MD) e i confronti (MD) finiscono nella
# cartella "fotografie" accanto a questo script.
#
# Solo lettura: non modifica il sistema, non termina processi,
# non fa chiamate di rete.
#
# Richiede Windows PowerShell 5.1. Meglio come amministratore.
# ============================================================

param(
    [string]$Azione = "",
    [string]$Nome = "",
    [string]$Prima = "",
    [string]$Dopo = ""
)

$ErrorActionPreference = "SilentlyContinue"

# ------------------------------------------------------------
# CONFIGURAZIONE
# ------------------------------------------------------------

$trustedPublishers = @(
    "Microsoft Corporation",
    "Google LLC",
    "Mozilla Corporation",
    "Discord Inc.",
    "Spotify AB",
    "Telegram FZ-LLC",
    "Samsung Electronics Co., Ltd.",
    "Logitech Inc.",
    "Razer USA Ltd.",
    "Piriform Software Ltd",
    "PrivaZer"
)

$suspiciousPatterns = @(
    "autokms", "kmsauto", "kmspico", "kmseldi", "kmsserver",
    "sppextcomobjpatcher", "skippeduac", "skipuac", "kmsservice"
)

$unusualPathFragments = @(
    "\temp\", "\downloads\", "\appdata\", "\users\public\", "\programdata\temp\"
)

$execExtensions = @("exe", "msi", "msp", "bat", "cmd", "com", "scr", "ps1", "vbs", "vbe", "js", "jse", "wsf", "hta", "lnk", "reg")

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) { $scriptDir = (Get-Location).Path }
$photoDir = Join-Path $scriptDir "fotografie"
if (-not (Test-Path -LiteralPath $photoDir)) {
    New-Item -ItemType Directory -Path $photoDir -Force | Out-Null
}

$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

$script:fileCache = @{}

# ------------------------------------------------------------
# SCHEMA DELLE SEZIONI
# Chiave    = campi che identificano una voce
# Confronta = campi di cui si segnala la modifica
# Colonne   = colonne mostrate nel report MD
# Tutte     = $true: nella fotografia MD mostra tutte le voci
#             $false: nella fotografia MD mostra solo le voci non OK
# Allarme   = "tutti" | "nonok" | "nessuno": quali voci nuove finiscono
#             in "Da guardare per prime"
# Persistenti = nel confronto mostra anche le voci non OK ancora presenti
# ------------------------------------------------------------

$schema = [ordered]@{

    connessioni = @{
        Titolo = "Connessioni TCP esterne"
        Chiave = @("Processo", "Percorso", "Indirizzo_remoto", "Porta_remota", "Protocollo")
        Confronta = @()
        Colonne = @("Processo", "Indirizzo_remoto", "Porta_remota", "Porta_locale", "Percorso", "Firma", "Verdetto")
        Tutte = $true
        Allarme = "nonok"
        Persistenti = $true
        Testo = { param($r) "$($r.Processo) -> $($r.Indirizzo_remoto):$($r.Porta_remota) ($($r.Percorso))" }
    }

    ascolto = @{
        Titolo = "Porte in ascolto (TCP e UDP)"
        Chiave = @("Protocollo", "Indirizzo", "Porta")
        Confronta = @("Processo", "Percorso")
        Colonne = @("Protocollo", "Indirizzo", "Porta", "Processo", "Percorso", "Firma", "Verdetto")
        Tutte = $true
        Allarme = "nonok"
        Persistenti = $false
        Testo = { param($r) "$($r.Protocollo) $($r.Indirizzo):$($r.Porta) - $($r.Processo) ($($r.Percorso))" }
    }

    processi = @{
        Titolo = "Processi"
        Chiave = @("Percorso", "Nome")
        Confronta = @("Firma", "Verdetto")
        Colonne = @("Nome", "PID", "Percorso", "Firma", "Publisher", "Verdetto", "Riga_di_comando")
        Tutte = $false
        Allarme = "nonok"
        Testo = { param($r) "$($r.Nome) (PID $($r.PID)) - $($r.Percorso)" }
    }

    servizi = @{
        Titolo = "Servizi di Windows"
        Chiave = @("Nome")
        Confronta = @("Stato", "Avvio", "Percorso", "Firma", "Verdetto")
        Colonne = @("Nome", "Nome_visualizzato", "Stato", "Avvio", "Percorso", "Firma", "Verdetto")
        Tutte = $false
        Allarme = "nonok"
        Testo = { param($r) "$($r.Nome) ($($r.Nome_visualizzato)) - stato: $($r.Stato), avvio: $($r.Avvio) - $($r.Percorso)" }
    }

    attivita = @{
        Titolo = "Attivita' pianificate"
        Chiave = @("Cartella", "Nome")
        Confronta = @("Stato", "Eseguibile", "Azione", "Verdetto")
        Colonne = @("Cartella", "Nome", "Stato", "Eseguibile", "Firma", "Verdetto")
        Tutte = $false
        Allarme = "tutti"
        Testo = { param($r) "$($r.Cartella)$($r.Nome) - $($r.Azione)" }
    }

    avvio = @{
        Titolo = "Avvio automatico"
        Chiave = @("Origine", "Nome")
        Confronta = @("Comando", "Verdetto")
        Colonne = @("Origine", "Nome", "Comando", "Firma", "Verdetto")
        Tutte = $true
        Allarme = "tutti"
        Testo = { param($r) "$($r.Nome) [$($r.Origine)] -> $($r.Comando)" }
    }

    registro = @{
        Titolo = "Registro di sistema (chiavi sorvegliate)"
        Chiave = @("Chiave", "Nome")
        Confronta = @("Valore", "Verdetto")
        Colonne = @("Chiave", "Nome", "Valore", "Verdetto")
        Tutte = $true
        Allarme = "tutti"
        AllarmeRimosse = $true
        Testo = { param($r) "$($r.Chiave) -> $($r.Nome) = $($r.Valore)" }
    }

    firewall = @{
        Titolo = "Regole del firewall (consentite, legate a un programma)"
        Chiave = @("Nome", "Direzione", "Programma")
        Confronta = @("Azione", "Profilo", "Verdetto")
        Colonne = @("Nome", "Direzione", "Profilo", "Programma", "Firma", "Verdetto")
        Tutte = $false
        Allarme = "tutti"
        Testo = { param($r) "$($r.Nome) [$($r.Direzione)] -> $($r.Programma)" }
    }

    estensioni = @{
        Titolo = "Estensioni del browser"
        Chiave = @("Browser", "Profilo", "Id")
        Confronta = @("Nome", "Percorso")
        Colonne = @("Browser", "Profilo", "Id", "Nome", "Percorso")
        Tutte = $true
        Allarme = "tutti"
        Testo = { param($r) "$($r.Browser) $($r.Profilo): $($r.Nome) ($($r.Id))" }
    }

    tracce = @{
        Titolo = "Tracce di esecuzione"
        Chiave = @("Tipo", "Voce")
        Confronta = @("Dettaglio", "Quando")
        Colonne = @("Tipo", "Voce", "Dettaglio", "Quando", "Verdetto")
        Tutte = $true
        Allarme = "nonok"
        Testo = { param($r) "$($r.Tipo) - $($r.Voce) $($r.Dettaglio)" }
    }
}

# ------------------------------------------------------------
# FUNZIONI DI SUPPORTO
# ------------------------------------------------------------

function Esc-Md {
    param($Text)
    if ($null -eq $Text) { return "" }
    $s = [string]$Text
    $s = $s -replace "`r?`n", " "
    $s = $s.Replace("|", "\|")
    $s = $s.Trim()
    if ($s.Length -gt 500) { $s = $s.Substring(0, 500) + "..." }
    return $s
}

function Add-MdTable {
    param($Lines, [string]$Title, [object[]]$Rows, [string[]]$Columns, [string]$Empty = "_Nessun elemento._")
    $Lines.Add("### $Title")
    $Lines.Add("")
    $rowsArr = @($Rows | Where-Object { $null -ne $_ })
    if ($rowsArr.Count -eq 0) { $Lines.Add($Empty); $Lines.Add(""); return }
    $header = @($Columns | ForEach-Object { ($_ -replace "_", " ") })
    $Lines.Add("| " + ($header -join " | ") + " |")
    $Lines.Add("| " + (@($Columns | ForEach-Object { "---" }) -join " | ") + " |")
    foreach ($r in $rowsArr) {
        $cells = @()
        foreach ($c in $Columns) {
            $cells += (Esc-Md $r.$c)
        }
        $Lines.Add("| " + ($cells -join " | ") + " |")
    }
    $Lines.Add("")
}

function Test-PrivateOrLocalIP {
    param([string]$IP)
    try { $address = [System.Net.IPAddress]::Parse($IP) } catch { return $false }
    if (($address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) -and $address.IsIPv4MappedToIPv6) {
        $address = $address.MapToIPv4()
    }
    if ($address.IsLoopback) { return $true }
    if ($address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
        $b = $address.GetAddressBytes()
        if ($b[0] -eq 0)   { return $true }
        if ($b[0] -eq 10)  { return $true }
        if (($b[0] -eq 100) -and (($b[1] -band 0xC0) -eq 64)) { return $true }
        if ($b[0] -eq 127) { return $true }
        if (($b[0] -eq 169) -and ($b[1] -eq 254)) { return $true }
        if (($b[0] -eq 172) -and ($b[1] -ge 16) -and ($b[1] -le 31)) { return $true }
        if (($b[0] -eq 192) -and ($b[1] -eq 168)) { return $true }
        if ($b[0] -ge 224) { return $true }
    } else {
        $b = $address.GetAddressBytes()
        if ($address.Equals([System.Net.IPAddress]::IPv6Any)) { return $true }
        if (($b[0] -band 0xFE) -eq 0xFC) { return $true }
        if (($b[0] -eq 0xFE) -and (($b[1] -band 0xC0) -eq 0x80)) { return $true }
        if ($b[0] -eq 0xFF) { return $true }
    }
    return $false
}

function Test-SensitivePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -eq "N/A") { return $false }
    $lower = $Path.ToLowerInvariant()
    foreach ($frag in $unusualPathFragments) {
        if ($lower -like "*$frag*") { return $true }
    }
    return $false
}

function Get-FileInfo {
    param([string]$Path)

    $res = [PSCustomObject]@{
        Exists = $false; File = ""; Signature = "N/A"; Publisher = "N/A"
        Company = "N/A"; Version = "N/A"
    }

    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -eq "N/A") { return $res }

    $clean = $Path.Trim()
    if ($clean.StartsWith('"')) {
        $i = $clean.IndexOf('"', 1)
        if ($i -gt 0) { $clean = $clean.Substring(1, $i - 1) }
    } elseif ($clean -match '^(.+?\.(exe|com|bat|cmd|ps1|vbs|vbe|js|jse|wsf|hta|scr|lnk|msi|dll|cpl))(\s|$)') {
        $clean = $matches[1]
    }
    if ($clean -like "*%*") { $clean = [Environment]::ExpandEnvironmentVariables($clean) }
    if ($clean -notmatch '[\\/:]') {
        $cand1 = Join-Path (Join-Path $env:SystemRoot "System32") $clean
        $cand2 = Join-Path $env:SystemRoot $clean
        if (Test-Path -LiteralPath $cand1) { $clean = $cand1 }
        elseif (Test-Path -LiteralPath $cand2) { $clean = $cand2 }
    }

    $key = $clean.ToLowerInvariant()
    if ($script:fileCache.ContainsKey($key)) { return $script:fileCache[$key] }
    $res.File = $clean

    if (-not (Test-Path -LiteralPath $clean -PathType Leaf)) {
        $script:fileCache[$key] = $res
        return $res
    }
    $res.Exists = $true

    try {
        $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($clean)
        if ($vi.CompanyName) { $res.Company = $vi.CompanyName }
        if ($vi.FileVersion) { $res.Version = $vi.FileVersion }
    } catch { }

    try {
        $sig = Get-AuthenticodeSignature -LiteralPath $clean -ErrorAction SilentlyContinue
        if ($sig) {
            $res.Signature = switch ($sig.Status) {
                "Valid"        { "Valid" }
                "NotSigned"    { "Unsigned" }
                "NotTrusted"   { "Untrusted" }
                "HashMismatch" { "Invalid hash" }
                default        { "Other ($($sig.Status))" }
            }
            if ($sig.SignerCertificate) {
                try {
                    $res.Publisher = $sig.SignerCertificate.GetNameInfo(
                        [System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
                } catch { }
            }
        }
    } catch { }

    $script:fileCache[$key] = $res
    return $res
}

function Get-WhitelistRules {
    $wlPath = Join-Path $scriptDir "whitelist.txt"
    $rules = @{
        Names      = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
        ExactPaths = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
        Prefixes   = New-Object System.Collections.Generic.List[string]
        Publishers = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
    }
    if (-not (Test-Path -LiteralPath $wlPath)) { return $rules }
    foreach ($line in @(Get-Content -LiteralPath $wlPath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        $t = ([string]$line).Trim().Trim('"')
        if ($t -eq "" -or $t.StartsWith("#")) { continue }
        if ($t.ToLowerInvariant().StartsWith("publisher:")) {
            $pub = $t.Substring(10).Trim()
            if ($pub -ne "") { [void]$rules.Publishers.Add($pub) }
            continue
        }
        $tExp = [Environment]::ExpandEnvironmentVariables($t)
        if ($tExp -match '[\\/:]') {
            $norm = $tExp.Replace("/", "\").ToLowerInvariant()
            if ($norm.EndsWith("\")) {
                $rules.Prefixes.Add($norm)
            } else {
                [void]$rules.ExactPaths.Add($norm)
                if (-not $norm.EndsWith(".exe") -and -not $norm.EndsWith(".dll") -and -not $norm.EndsWith(".bat") -and -not $norm.EndsWith(".ps1")) {
                    $rules.Prefixes.Add($norm + "\")
                }
            }
        } else {
            [void]$rules.Names.Add($tExp)
        }
    }
    return $rules
}

$script:whitelistRules = Get-WhitelistRules

function Test-Whitelisted {
    param([string]$Name = "", [string]$Path = "", [string]$Publisher = "")

    $r = $script:whitelistRules
    if ($null -eq $r) { return $false }

    if (-not [string]::IsNullOrWhiteSpace($Publisher) -and $Publisher -ne "N/A") {
        if ($r.Publishers.Contains($Publisher.Trim())) { return $true }
    }

    if (-not [string]::IsNullOrWhiteSpace($Name) -and $Name -ne "N/A") {
        $leafName = [System.IO.Path]::GetFileName($Name.Trim())
        if ($leafName -and $r.Names.Contains($leafName)) { return $true }
    }

    if (-not [string]::IsNullOrWhiteSpace($Path) -and $Path -ne "N/A") {
        $clean = $Path.Trim().Trim('"')
        $norm = $clean.Replace("/", "\").ToLowerInvariant()
        if ($r.ExactPaths.Contains($norm)) { return $true }
        foreach ($pref in $r.Prefixes) {
            if ($norm.StartsWith($pref)) { return $true }
        }
        $leaf = [System.IO.Path]::GetFileName($clean)
        if ($leaf -and $r.Names.Contains($leaf)) { return $true }
    }
    return $false
}

function Get-Verdict {
    param([string]$Name, [string]$Path, [object]$Info)

    $text = ("$Name $Path").ToLowerInvariant()
    foreach ($p in $suspiciousPatterns) {
        if ($text -like "*$p*") { return "SOSPETTO (nome noto)" }
    }

    $pubVal = if ($Info) { [string]$Info.Publisher } else { "" }
    $fileVal = if ($Info -and $Info.File) { [string]$Info.File } else { $Path }
    if (Test-Whitelisted -Name $Name -Path $fileVal -Publisher $pubVal) {
        return "OK (whitelist)"
    }

    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -eq "N/A") { return "N/D" }

    if (-not $Info.Exists) { return "DA VERIFICARE (file non trovato)" }

    $trusted = ($Info.Signature -eq "Valid") -and ($trustedPublishers -contains $Info.Publisher)
    if ($trusted) { return "OK" }

    $sens = Test-SensitivePath $Info.File

    if ($Info.Signature -eq "Valid") {
        if ($sens) { return "DA VERIFICARE (percorso)" }
        return "OK"
    }
    if ($sens) { return "SOSPETTO (percorso/firma)" }
    return "DA VERIFICARE (firma)"
}

function Test-Flagged {
    param([string]$Verdict)
    return (($Verdict -like "SOSPETTO*") -or ($Verdict -like "DA VERIFICARE*"))
}

function Get-VerdictCounts {
    param([object[]]$Rows)
    $r = [PSCustomObject]@{ Total = 0; Ok = 0; DaVerificare = 0; Sospetti = 0; ND = 0 }
    foreach ($row in @($Rows)) {
        if ($null -eq $row) { continue }
        $r.Total++
        $v = ""
        if ($row.PSObject.Properties["Verdetto"]) { $v = [string]$row.Verdetto }
        if ($v -like "SOSPETTO*") { $r.Sospetti++ }
        elseif ($v -like "DA VERIFICARE*") { $r.DaVerificare++ }
        elseif ($v -like "OK*") { $r.Ok++ }
        else { $r.ND++ }
    }
    return $r
}

function Get-RegValues {
    param([string]$Hive, [string]$KeyPath)
    $out = @()
    try {
        $key = Get-Item -LiteralPath ("Registry::$Hive\$KeyPath") -ErrorAction Stop
        foreach ($n in @($key.GetValueNames())) {
            if ([string]::IsNullOrWhiteSpace($n)) { continue }
            $v = $key.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($v -is [array]) { $v = ($v -join "; ") }
            $out += [PSCustomObject]@{ Nome = $n; Valore = [string]$v }
        }
    } catch { }
    return $out
}

function Get-RegValue {
    param([string]$Hive, [string]$KeyPath, [string]$Name)
    if ($Name -eq "(Predefinito)") { $Name = "" }
    try {
        $key = Get-Item -LiteralPath ("Registry::$Hive\$KeyPath") -ErrorAction Stop
        if (@($key.GetValueNames()) -contains $Name) {
            $v = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($v -is [array]) { $v = ($v -join "; ") }
            return [string]$v
        }
    } catch { }
    return $null
}

function ConvertFrom-Rot13 {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return "" }
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $Text.ToCharArray()) {
        $code = [int]$ch
        if ($code -ge 65 -and $code -le 90) { $code = 65 + (($code - 65 + 13) % 26) }
        elseif ($code -ge 97 -and $code -le 122) { $code = 97 + (($code - 97 + 13) % 26) }
        [void]$sb.Append([char]$code)
    }
    return $sb.ToString()
}

# ------------------------------------------------------------
# RACCOLTA DATI
# ------------------------------------------------------------

function Get-ProcessiData {
    $script:procByPid = @{}
    $list = New-Object System.Collections.Generic.List[object]
    $rawProcs = @()
    try { $rawProcs = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop) } catch { $rawProcs = @() }

    foreach ($p in $rawProcs) {
        $procId = [int]$p.ProcessId
        $path = [string]$p.ExecutablePath
        if ([string]::IsNullOrWhiteSpace($path)) { $path = "N/A" }
        $info = Get-FileInfo -Path $path
        $verdict = Get-Verdict -Name ([string]$p.Name) -Path $path -Info $info
        $row = [PSCustomObject]@{
            Nome            = [string]$p.Name
            PID             = $procId
            Percorso        = $path
            Firma           = $info.Signature
            Publisher       = $info.Publisher
            Azienda         = $info.Company
            Versione        = $info.Version
            Riga_di_comando = [string]$p.CommandLine
            Verdetto        = $verdict
        }
        $list.Add($row)
        $script:procByPid[$procId] = $row
    }
    return @($list | Sort-Object Nome, PID)
}

function Get-ProcInfo {
    param([int]$ProcId)
    if ($script:procByPid.ContainsKey($ProcId)) { return $script:procByPid[$ProcId] }
    return $null
}

function Get-ConnessioniData {
    $list = New-Object System.Collections.Generic.List[object]
    $conns = @()
    try {
        $conns = @(Get-NetTCPConnection -State Established -ErrorAction Stop | Where-Object { -not (Test-PrivateOrLocalIP ([string]$_.RemoteAddress)) })
    } catch { $conns = @() }

    foreach ($c in $conns) {
        $pr = Get-ProcInfo -ProcId ([int]$c.OwningProcess)
        $nome = "N/A"; $path = "N/A"; $firma = "N/A"; $verdetto = "N/D"
        if ($pr) { $nome = $pr.Nome; $path = $pr.Percorso; $firma = $pr.Firma; $verdetto = $pr.Verdetto }
        $list.Add([PSCustomObject]@{
            Processo         = $nome
            PID              = [int]$c.OwningProcess
            Indirizzo_remoto = [string]$c.RemoteAddress
            Porta_remota     = [int]$c.RemotePort
            Porta_locale     = [int]$c.LocalPort
            Protocollo       = "TCP"
            Percorso         = $path
            Firma            = $firma
            Verdetto         = $verdetto
        })
    }
    return @($list | Sort-Object Processo, Indirizzo_remoto, Porta_remota, Percorso -Unique)
}

function Get-AscoltoData {
    $list = New-Object System.Collections.Generic.List[object]

    $tcp = @()
    try { $tcp = @(Get-NetTCPConnection -State Listen -ErrorAction Stop) } catch { $tcp = @() }
    foreach ($c in $tcp) {
        $pr = Get-ProcInfo -ProcId ([int]$c.OwningProcess)
        $nome = "N/A"; $path = "N/A"; $firma = "N/A"; $verdetto = "N/D"
        if ($pr) { $nome = $pr.Nome; $path = $pr.Percorso; $firma = $pr.Firma; $verdetto = $pr.Verdetto }
        $list.Add([PSCustomObject]@{
            Protocollo = "TCP"
            Indirizzo  = [string]$c.LocalAddress
            Porta      = [int]$c.LocalPort
            Processo   = $nome
            PID        = [int]$c.OwningProcess
            Percorso   = $path
            Firma      = $firma
            Verdetto   = $verdetto
        })
    }

    $udp = @()
    try { $udp = @(Get-NetUDPEndpoint -ErrorAction Stop) } catch { $udp = @() }
    foreach ($u in $udp) {
        $pr = Get-ProcInfo -ProcId ([int]$u.OwningProcess)
        $nome = "N/A"; $path = "N/A"; $firma = "N/A"; $verdetto = "N/D"
        if ($pr) { $nome = $pr.Nome; $path = $pr.Percorso; $firma = $pr.Firma; $verdetto = $pr.Verdetto }
        $list.Add([PSCustomObject]@{
            Protocollo = "UDP"
            Indirizzo  = [string]$u.LocalAddress
            Porta      = [int]$u.LocalPort
            Processo   = $nome
            PID        = [int]$u.OwningProcess
            Percorso   = $path
            Firma      = $firma
            Verdetto   = $verdetto
        })
    }

    return @($list | Sort-Object Protocollo, Porta, Indirizzo, Processo, Percorso)
}

function Get-ServiziData {
    $list = New-Object System.Collections.Generic.List[object]
    $svcs = @()
    try { $svcs = @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop) } catch { $svcs = @() }

    foreach ($s in $svcs) {
        $sp = [string]$s.PathName
        if ([string]::IsNullOrWhiteSpace($sp)) { $sp = "N/A" }
        $info = Get-FileInfo -Path $sp
        $verdict = Get-Verdict -Name ("$($s.Name) $($s.DisplayName)") -Path $sp -Info $info
        if (($s.State -eq "Stopped") -and ($s.StartMode -eq "Disabled") -and ($verdict -notlike "SOSPETTO*")) {
            $verdict = "OK (disabilitato)"
        }
        $list.Add([PSCustomObject]@{
            Nome              = [string]$s.Name
            Nome_visualizzato = [string]$s.DisplayName
            Stato             = [string]$s.State
            Avvio             = [string]$s.StartMode
            Percorso          = $sp
            Firma             = $info.Signature
            Verdetto          = $verdict
        })
    }
    return @($list | Sort-Object Nome)
}

function Get-AttivitaData {
    $list = New-Object System.Collections.Generic.List[object]
    $tasks = @()
    try { $tasks = @(Get-ScheduledTask -ErrorAction Stop) } catch { $tasks = @() }

    foreach ($t in $tasks) {
        $cartella = [string]$t.TaskPath
        $nome = [string]$t.TaskName
        $exePath = "N/A"
        $azioni = @()
        foreach ($act in @($t.Actions)) {
            $ex = ""
            try { $ex = [string]$act.Execute } catch { $ex = "" }
            if ($ex) {
                if ($exePath -eq "N/A") { $exePath = $ex }
                $arg = ""
                try { $arg = [string]$act.Arguments } catch { $arg = "" }
                $linea = $ex
                if ($arg) { $linea = "$linea $arg" }
                $azioni += $linea
            }
        }
        $azione = ($azioni -join " ; ")
        $info = Get-FileInfo -Path $exePath
        $verdict = Get-Verdict -Name ("$cartella $nome") -Path $exePath -Info $info
        if ($cartella -like "\Microsoft\Windows\*") {
            if ($verdict -like "DA VERIFICARE (file non trovato)*" -or $verdict -eq "N/D") {
                $verdict = "OK (attivita' di sistema)"
            }
        }
        $list.Add([PSCustomObject]@{
            Cartella   = $cartella
            Nome       = $nome
            Stato      = [string]$t.State
            Eseguibile = $exePath
            Azione     = $azione
            Firma      = $info.Signature
            Verdetto   = $verdict
        })
    }
    return @($list | Sort-Object Cartella, Nome)
}

function Get-AvvioData {
    $list = New-Object System.Collections.Generic.List[object]

    $runKeys = @(
        @{ H = "HKEY_LOCAL_MACHINE"; K = "Software\Microsoft\Windows\CurrentVersion\Run"; O = "HKLM\Run" },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "Software\Microsoft\Windows\CurrentVersion\RunOnce"; O = "HKLM\RunOnce" },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run"; O = "HKLM\Run (32 bit)" },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "Software\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce"; O = "HKLM\RunOnce (32 bit)" },
        @{ H = "HKEY_CURRENT_USER"; K = "Software\Microsoft\Windows\CurrentVersion\Run"; O = "HKCU\Run" },
        @{ H = "HKEY_CURRENT_USER"; K = "Software\Microsoft\Windows\CurrentVersion\RunOnce"; O = "HKCU\RunOnce" }
    )

    foreach ($rk in $runKeys) {
        foreach ($v in @(Get-RegValues -Hive $rk.H -KeyPath $rk.K)) {
            if ($null -eq $v) { continue }
            if ([string]::IsNullOrWhiteSpace($v.Valore)) { continue }
            $info = Get-FileInfo -Path $v.Valore
            $verdict = Get-Verdict -Name ("$($rk.K) $($v.Nome)") -Path $v.Valore -Info $info
            $list.Add([PSCustomObject]@{
                Origine  = $rk.O
                Nome     = [string]$v.Nome
                Comando  = [string]$v.Valore
                Firma    = $info.Signature
                Verdetto = $verdict
            })
        }
    }

    $startupDirs = @(
        @{ Path = [Environment]::GetFolderPath("Startup"); O = "Cartella Avvio utente" },
        @{ Path = [Environment]::GetFolderPath("CommonStartup"); O = "Cartella Avvio comune" }
    )
    foreach ($sd in $startupDirs) {
        if ([string]::IsNullOrWhiteSpace($sd.Path)) { continue }
        if (-not (Test-Path -LiteralPath $sd.Path)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $sd.Path -File -Force -ErrorAction SilentlyContinue)) {
            if ($f.Name -ieq "desktop.ini") { continue }
            $info = Get-FileInfo -Path $f.FullName
            $verdict = Get-Verdict -Name $f.Name -Path $f.FullName -Info $info
            $list.Add([PSCustomObject]@{
                Origine  = $sd.O
                Nome     = $f.Name
                Comando  = $f.FullName
                Firma    = $info.Signature
                Verdetto = $verdict
            })
        }
    }

    return @($list | Sort-Object Origine, Nome)
}

function Get-RegistroData {
    $list = New-Object System.Collections.Generic.List[object]

    $checks = @(
        @{ H = "HKEY_LOCAL_MACHINE"; K = "SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"; N = @("Shell", "Userinit", "Notify", "AppSetup", "Taskman", "VmApplet") },
        @{ H = "HKEY_CURRENT_USER";  K = "SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"; N = @("Shell", "Userinit") },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "SOFTWARE\Microsoft\Windows NT\CurrentVersion\Windows"; N = @("AppInit_DLLs", "LoadAppInit_DLLs") },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "SOFTWARE\WOW6432Node\Microsoft\Windows NT\CurrentVersion\Windows"; N = @("AppInit_DLLs", "LoadAppInit_DLLs") },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "SOFTWARE\Microsoft\Command Processor"; N = @("AutoRun") },
        @{ H = "HKEY_CURRENT_USER";  K = "Software\Microsoft\Command Processor"; N = @("AutoRun") },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "SYSTEM\CurrentControlSet\Control\Session Manager"; N = @("BootExecute") },
        @{ H = "HKEY_LOCAL_MACHINE"; K = "Software\Classes\exefile\shell\open\command"; N = @("(Predefinito)") },
        @{ H = "HKEY_CURRENT_USER";  K = "Software\Classes\exefile\shell\open\command"; N = @("(Predefinito)") }
    )

    foreach ($c in $checks) {
        foreach ($n in $c.N) {
            $val = Get-RegValue -Hive $c.H -KeyPath $c.K -Name $n
            if ($null -eq $val) { continue }
            if ([string]::IsNullOrWhiteSpace($val)) { continue }
            $info = Get-FileInfo -Path $val
            $verdict = Get-Verdict -Name ("$($c.K) $n") -Path $val -Info $info
            if ($verdict -like "DA VERIFICARE (file non trovato)*") { $verdict = "N/D" }
            $list.Add([PSCustomObject]@{
                Chiave   = "$($c.H)\$($c.K)"
                Nome     = $n
                Valore   = [string]$val
                Verdetto = $verdict
            })
        }
    }

    foreach ($h in @("HKEY_LOCAL_MACHINE", "HKEY_CURRENT_USER")) {
        $k = "Software\Microsoft\Windows\CurrentVersion\Policies\Explorer\Run"
        foreach ($v in @(Get-RegValues -Hive $h -KeyPath $k)) {
            if ($null -eq $v) { continue }
            if ([string]::IsNullOrWhiteSpace($v.Valore)) { continue }
            $info = Get-FileInfo -Path $v.Valore
            $verdict = Get-Verdict -Name ("$k $($v.Nome)") -Path $v.Valore -Info $info
            if ($verdict -like "DA VERIFICARE (file non trovato)*") { $verdict = "N/D" }
            $list.Add([PSCustomObject]@{
                Chiave   = "$h\$k"
                Nome     = [string]$v.Nome
                Valore   = [string]$v.Valore
                Verdetto = $verdict
            })
        }
    }

    # Image File Execution Options: voci con "Debugger"
    try {
        $ifeoPath = "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options"
        foreach ($sub in @(Get-ChildItem -LiteralPath $ifeoPath -ErrorAction Stop)) {
            $dbg = $sub.GetValue("Debugger", $null)
            if ($null -eq $dbg) { continue }
            $val = [string]$dbg
            $info = Get-FileInfo -Path $val
            $verdict = Get-Verdict -Name ("IFEO $($sub.PSChildName)") -Path $val -Info $info
            if ($verdict -like "DA VERIFICARE (file non trovato)*") { $verdict = "N/D" }
            $list.Add([PSCustomObject]@{
                Chiave   = "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$($sub.PSChildName)"
                Nome     = "Debugger"
                Valore   = $val
                Verdetto = $verdict
            })
        }
    } catch { }

    return @($list | Sort-Object Chiave, Nome)
}

function Get-FirewallData {
    $list = New-Object System.Collections.Generic.List[object]

    $rules = @()
    try { $rules = @(Get-NetFirewallRule -Enabled True -Action Allow -ErrorAction Stop) } catch { $rules = @() }
    if ($rules.Count -eq 0) { return @() }

    $filtri = @{}
    try {
        foreach ($af in @(Get-NetFirewallApplicationFilter -ErrorAction Stop)) {
            if ($null -eq $af) { continue }
            $id = [string]$af.InstanceID
            if ($id -ne "" -and -not $filtri.ContainsKey($id)) { $filtri[$id] = [string]$af.Program }
        }
    } catch { }

    foreach ($r in $rules) {
        $id = [string]$r.InstanceID
        if (-not $filtri.ContainsKey($id)) { continue }
        $prog = [string]$filtri[$id]
        if ([string]::IsNullOrWhiteSpace($prog)) { continue }
        if ($prog -ieq "Any" -or $prog -ieq "System") { continue }
        $info = Get-FileInfo -Path $prog
        $verdict = Get-Verdict -Name ([string]$r.DisplayName) -Path $prog -Info $info
        $list.Add([PSCustomObject]@{
            Nome       = [string]$r.DisplayName
            Direzione  = [string]$r.Direction
            Azione     = [string]$r.Action
            Profilo    = [string]$r.Profile
            Programma  = $prog
            Firma      = $info.Signature
            Verdetto   = $verdict
        })
    }

    return @($list | Sort-Object Nome, Direzione, Programma -Unique)
}

function Get-EstensioniData {
    $list = New-Object System.Collections.Generic.List[object]

    $browsers = @(
        @{ Nome = "Chrome"; Dir = (Join-Path $env:LOCALAPPDATA "Google\Chrome\User Data") },
        @{ Nome = "Edge";   Dir = (Join-Path $env:LOCALAPPDATA "Microsoft\Edge\User Data") },
        @{ Nome = "Brave";  Dir = (Join-Path $env:LOCALAPPDATA "BraveSoftware\Brave-Browser\User Data") }
    )

    foreach ($b in $browsers) {
        if (-not (Test-Path -LiteralPath $b.Dir)) { continue }
        foreach ($prof in @(Get-ChildItem -LiteralPath $b.Dir -Directory -ErrorAction SilentlyContinue)) {
            $extDir = Join-Path $prof.FullName "Extensions"
            if (-not (Test-Path -LiteralPath $extDir)) { continue }
            foreach ($ext in @(Get-ChildItem -LiteralPath $extDir -Directory -ErrorAction SilentlyContinue)) {
                $verDir = @(Get-ChildItem -LiteralPath $ext.FullName -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1)
                $nome = ""
                $perc = $ext.FullName
                if ($verDir.Count -gt 0) {
                    $perc = $verDir[0].FullName
                    $mf = Join-Path $perc "manifest.json"
                    if (Test-Path -LiteralPath $mf) {
                        try {
                            $m = Get-Content -LiteralPath $mf -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
                            $n = [string]$m.name
                            if ($n -and -not $n.StartsWith("__MSG_")) { $nome = $n }
                        } catch { }
                    }
                }
                $list.Add([PSCustomObject]@{
                    Browser  = $b.Nome
                    Profilo  = $prof.Name
                    Id       = $ext.Name
                    Nome     = $nome
                    Percorso = $perc
                })
            }
        }
    }

    # Firefox: file .xpi o cartelle nella cartella extensions di ogni profilo
    $ffDir = Join-Path $env:APPDATA "Mozilla\Firefox\Profiles"
    if (Test-Path -LiteralPath $ffDir) {
        foreach ($prof in @(Get-ChildItem -LiteralPath $ffDir -Directory -ErrorAction SilentlyContinue)) {
            $extDir = Join-Path $prof.FullName "extensions"
            if (-not (Test-Path -LiteralPath $extDir)) { continue }
            foreach ($e in @(Get-ChildItem -LiteralPath $extDir -Force -ErrorAction SilentlyContinue)) {
                $id = $e.Name
                if ($e.Name -like "*.xpi") { $id = $e.BaseName }
                $list.Add([PSCustomObject]@{
                    Browser  = "Firefox"
                    Profilo  = $prof.Name
                    Id       = $id
                    Nome     = ""
                    Percorso = $e.FullName
                })
            }
        }
    }

    return @($list | Sort-Object Browser, Profilo, Id -Unique)
}

function Get-TracceData {
    $list = New-Object System.Collections.Generic.List[object]

    # --- Prefetch ---
    try {
        $pfDir = Join-Path $env:SystemRoot "Prefetch"
        foreach ($f in @(Get-ChildItem -LiteralPath $pfDir -Filter "*.pf" -File -ErrorAction Stop)) {
            $list.Add([PSCustomObject]@{
                Tipo      = "Prefetch"
                Voce      = $f.Name
                Dettaglio = ""
                Quando    = $f.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
                Verdetto  = "N/D"
            })
        }
    } catch { }

    # --- Esegui (RunMRU) ---
    try {
        $mruKey = Get-Item -LiteralPath "Registry::HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\RunMRU" -ErrorAction Stop
        foreach ($n in @($mruKey.GetValueNames())) {
            if ([string]::IsNullOrWhiteSpace($n) -or $n -ieq "MRUList") { continue }
            $v = [string]$mruKey.GetValue($n, "", [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ([string]::IsNullOrWhiteSpace($v)) { continue }
            if ($v.Length -gt 2 -and $v.EndsWith("\1")) { $v = $v.Substring(0, $v.Length - 2) }
            $info = Get-FileInfo -Path $v
            $verdict = Get-Verdict -Name $v -Path $v -Info $info
            if ($verdict -like "DA VERIFICARE (file non trovato)*") { $verdict = "N/D" }
            $list.Add([PSCustomObject]@{
                Tipo      = "Esegui (RunMRU)"
                Voce      = $v
                Dettaglio = ""
                Quando    = ""
                Verdetto  = $verdict
            })
        }
    } catch { }

    # --- UserAssist ---
    try {
        $uaRoot = "Registry::HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\UserAssist"
        foreach ($g in @(Get-ChildItem -LiteralPath $uaRoot -ErrorAction Stop)) {
            $cnt = Join-Path $g.PSPath "Count"
            if (-not (Test-Path -LiteralPath $cnt)) { continue }
            $key = Get-Item -LiteralPath $cnt -ErrorAction SilentlyContinue
            if (-not $key) { continue }
            foreach ($n in @($key.GetValueNames())) {
                if ([string]::IsNullOrWhiteSpace($n)) { continue }
                $raw = $key.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if ($raw -isnot [byte[]]) { continue }
                $bytes = [byte[]]$raw
                $quando = ""
                $esecuzioni = 0
                if ($bytes.Length -ge 8) { $esecuzioni = [BitConverter]::ToInt32($bytes, 4) }
                if ($bytes.Length -ge 68) {
                    $ft = [BitConverter]::ToInt64($bytes, 60)
                    if ($ft -gt 0) {
                        try { $quando = [datetime]::FromFileTimeUtc($ft).ToLocalTime().ToString("yyyy-MM-dd HH:mm:ss") } catch { $quando = "" }
                    }
                }
                $decoded = ConvertFrom-Rot13 $n
                if ($decoded -match '^UEME_') { continue }
                $list.Add([PSCustomObject]@{
                    Tipo      = "UserAssist"
                    Voce      = $decoded
                    Dettaglio = "esecuzioni: $esecuzioni"
                    Quando    = $quando
                    Verdetto  = "N/D"
                })
            }
        }
    } catch { }

    # --- Documenti recenti ---
    try {
        $recDir = [Environment]::GetFolderPath("Recent")
        if ($recDir -and (Test-Path -LiteralPath $recDir)) {
            foreach ($f in @(Get-ChildItem -LiteralPath $recDir -Filter "*.lnk" -File -ErrorAction Stop)) {
                $list.Add([PSCustomObject]@{
                    Tipo      = "Documento recente"
                    Voce      = $f.Name
                    Dettaglio = ""
                    Quando    = $f.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
                    Verdetto  = "N/D"
                })
            }
        }
    } catch { }

    # --- File scaricati da Internet (marca Zone.Identifier in Downloads) ---
    try {
        $dl = Join-Path $env:USERPROFILE "Downloads"
        if (Test-Path -LiteralPath $dl) {
            $cutoff = (Get-Date).AddDays(-14)
            $files = @(Get-ChildItem -LiteralPath $dl -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $cutoff })
            foreach ($f in $files) {
                $z = $null
                try { $z = @(Get-Content -LiteralPath $f.FullName -Stream "Zone.Identifier" -ErrorAction Stop) } catch { $z = $null }
                if ($null -eq $z) { continue }
                $zona = ""; $origine = ""
                foreach ($line in $z) {
                    $ln = [string]$line
                    if ($ln -like "ZoneId=*") { $zona = $ln.Substring(7) }
                    elseif ($ln -like "HostUrl=*") { $origine = $ln.Substring(8) }
                    elseif ($ln -like "ReferrerUrl=*" -and -not $origine) { $origine = $ln.Substring(12) }
                }
                $ext = $f.Extension.TrimStart(".").ToLowerInvariant()
                $verdict = "N/D"
                if ($execExtensions -contains $ext) {
                    $info = Get-FileInfo -Path $f.FullName
                    $verdict = Get-Verdict -Name $f.Name -Path $f.FullName -Info $info
                }
                $dett = "$($f.FullName)"
                if ($zona -or $origine) {
                    $dett = "$dett (zona: $zona"
                    if ($origine) { $dett = "$dett, origine: $origine" }
                    $dett = "$dett)"
                }
                $list.Add([PSCustomObject]@{
                    Tipo      = "File scaricato"
                    Voce      = $f.Name
                    Dettaglio = $dett
                    Quando    = $f.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
                    Verdetto  = $verdict
                })
            }
        }
    } catch { }

    # --- Eventi di Windows Defender ---
    try {
        # 1116/1117/1118/1119 = minacce rilevate o bloccate; 5001 = protezione in tempo reale disattivata
        $evs = @(Get-WinEvent -FilterHashtable @{ LogName = "Microsoft-Windows-Windows Defender/Operational"; Id = 1116, 1117, 1118, 1119, 5001 } -MaxEvents 100 -ErrorAction Stop)
        foreach ($ev in $evs) {
            $msg = [string]$ev.Message
            $msg = ($msg -replace "\s+", " ").Trim()
            if ($msg.Length -gt 400) { $msg = $msg.Substring(0, 400) + "..." }
            $list.Add([PSCustomObject]@{
                Tipo      = "Defender"
                Voce      = "Evento $($ev.Id)"
                Dettaglio = $msg
                Quando    = $ev.TimeCreated.ToString("yyyy-MM-dd HH:mm:ss")
                Verdetto  = "N/D"
            })
        }
    } catch { }

    # --- File hosts ---
    try {
        $hostsPath = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"
        if (Test-Path -LiteralPath $hostsPath) {
            $hData = (Get-Item -LiteralPath $hostsPath).LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
            foreach ($line in @(Get-Content -LiteralPath $hostsPath -ErrorAction Stop)) {
                $ln = ([string]$line).Trim()
                if ($ln -eq "" -or $ln.StartsWith("#")) { continue }
                $list.Add([PSCustomObject]@{
                    Tipo      = "Hosts"
                    Voce      = $ln
                    Dettaglio = ""
                    Quando    = $hData
                    Verdetto  = "N/D"
                })
            }
        }
    } catch { }

    return @($list | Sort-Object Tipo, Voce, Quando)
}

# ------------------------------------------------------------
# DIFFERENZE
# ------------------------------------------------------------

function Format-Key {
    param($Row, [string[]]$Chiave, [string]$Sep)
    $parts = @()
    foreach ($c in $Chiave) { $parts += [string]$Row.$c }
    return ($parts -join $Sep)
}

function Format-KeyText {
    param($Row, [string[]]$Chiave)
    $parts = @()
    foreach ($c in $Chiave) { $parts += [string]$Row.$c }
    return ($parts -join " | ")
}

function Get-DiffRows {
    param([object[]]$Before, [object[]]$After, [string[]]$Chiave, [string[]]$Confronta)

    $sep = [string][char]1
    $beforeMap = @{}
    $afterMap = @{}

    foreach ($r in @($Before)) {
        if ($null -eq $r) { continue }
        $k = Format-Key $r $Chiave $sep
        if (-not $beforeMap.ContainsKey($k)) { $beforeMap[$k] = @() }
        $beforeMap[$k] = @($beforeMap[$k]) + $r
    }
    foreach ($r in @($After)) {
        if ($null -eq $r) { continue }
        $k = Format-Key $r $Chiave $sep
        if (-not $afterMap.ContainsKey($k)) { $afterMap[$k] = @() }
        $afterMap[$k] = @($afterMap[$k]) + $r
    }

    $added = New-Object System.Collections.Generic.List[object]
    $removed = New-Object System.Collections.Generic.List[object]
    $changed = New-Object System.Collections.Generic.List[object]
    $addedKeys = @{}

    foreach ($k in @($afterMap.Keys)) {
        if (-not $beforeMap.ContainsKey($k)) {
            $added.Add(@($afterMap[$k])[0])
            $addedKeys[$k] = $true
            continue
        }
        $b = @($beforeMap[$k])[0]
        $a = @($afterMap[$k])[0]
        foreach ($f in @($Confronta)) {
            $vb = [string]$b.$f
            $va = [string]$a.$f
            if ($vb -ne $va) {
                $changed.Add([PSCustomObject]@{
                    Identificativo = (Format-KeyText $a $Chiave)
                    Campo          = $f
                    Prima          = $vb
                    Dopo           = $va
                })
            }
        }
    }
    foreach ($k in @($beforeMap.Keys)) {
        if (-not $afterMap.ContainsKey($k)) { $removed.Add(@($beforeMap[$k])[0]) }
    }

    return [PSCustomObject]@{
        Added = @($added.ToArray())
        Removed = @($removed.ToArray())
        Changed = @($changed.ToArray())
        AddedKeys = $addedKeys
    }
}

function Add-Alarm {
    param($Alarms, $Seen, [string]$Text)
    if (-not $Seen.ContainsKey($Text)) {
        $Seen[$Text] = $true
        $Alarms.Add($Text)
    }
}

function Format-AlarmLine {
    param([string]$Prefisso, $Row, [object]$Cfg)
    $v = ""
    if ($Row.PSObject.Properties["Verdetto"]) { $v = [string]$Row.Verdetto }
    $testo = ""
    try { $testo = [string](& $Cfg.Testo $Row) } catch { $testo = "" }
    if ($v -ne "" -and $v -ne "N/D") { return "- [$v] $Prefisso $testo" }
    return "- $Prefisso $testo"
}

function Apply-WhitelistToRows {
    param([object[]]$Rows, [string]$SectionName)
    $out = New-Object System.Collections.Generic.List[object]
    foreach ($row in @($Rows)) {
        if ($null -eq $row) { continue }
        if ($SectionName -eq "tracce" -and ([string]$row.Tipo -eq "UserAssist") -and ([string]$row.Voce -match '^UEME_')) {
            continue
        }
        $clone = $row.PSObject.Copy()
        if ($clone.PSObject.Properties["Verdetto"]) {
            $candName = ""
            foreach ($nf in @("Processo", "Nome", "Voce")) {
                if ($clone.PSObject.Properties[$nf] -and $clone.$nf) { $candName = [string]$clone.$nf; break }
            }
            $candPath = ""
            foreach ($pf in @("Percorso", "Programma", "Eseguibile", "Comando", "Dettaglio")) {
                if ($clone.PSObject.Properties[$pf] -and $clone.$pf -and [string]$clone.$pf -ne "N/A") {
                    $candPath = [string]$clone.$pf
                    break
                }
            }
            $candPub = if ($clone.PSObject.Properties["Publisher"]) { [string]$clone.Publisher } else { "" }
            if (Test-Whitelisted -Name $candName -Path $candPath -Publisher $candPub) {
                $clone.Verdetto = "OK (whitelist)"
            }
        }
        $out.Add($clone)
    }
    return @($out.ToArray())
}

function Build-DiffMd {
    param($Before, $After, [string]$NomePrima, [string]$NomeDopo)

    $script:whitelistRules = Get-WhitelistRules

    $header = New-Object System.Collections.Generic.List[string]
    $short  = New-Object System.Collections.Generic.List[string]
    $body   = New-Object System.Collections.Generic.List[string]
    $alarms = New-Object System.Collections.Generic.List[string]
    $seen   = @{}

    $header.Add("# Confronto stato sistema")
    $header.Add("")
    $header.Add("- **Fotografia PRIMA**: $($Before.generato) (etichetta: $($Before.etichetta)) - ``$NomePrima``")
    $header.Add("- **Fotografia DOPO**: $($After.generato) (etichetta: $($After.etichetta)) - ``$NomeDopo``")
    try {
        $t1 = [datetimeoffset]::Parse([string]$Before.generato)
        $t2 = [datetimeoffset]::Parse([string]$After.generato)
        $diff = $t2 - $t1
        $testoDiff = ""
        if ($diff.TotalSeconds -lt 0) { $testoDiff = "la foto DOPO e' precedente alla foto PRIMA" }
        elseif ($diff.TotalSeconds -lt 60) { $testoDiff = ("{0:N0} secondi" -f $diff.TotalSeconds) }
        elseif ($diff.TotalMinutes -lt 60) { $testoDiff = ("{0:N0} minuti {1:N0} secondi" -f [math]::Floor($diff.TotalMinutes), $diff.Seconds) }
        else { $testoDiff = ("{0:N0} ore {1:N0} minuti" -f [math]::Floor($diff.TotalHours), $diff.Minutes) }
        $header.Add("- **Intervallo tra le due fotografie**: $testoDiff")
    } catch { }
    if ($After.amministratore) { $header.Add("- **Esecuzione come amministratore**: si") }
    else { $header.Add("- **Esecuzione come amministratore**: no (alcuni dati possono mancare)") }
    $header.Add("")

    $short.Add("## In breve")
    $short.Add("")
    $short.Add("| Sezione | Nuovi | Rimossi | Modificati |")
    $short.Add("|---|---:|---:|---:|")

    foreach ($nome in $schema.Keys) {
        $cfg = $schema[$nome]

        $bRows = @()
        $aRows = @()
        if ($Before.sezioni -and $Before.sezioni.PSObject.Properties[$nome]) {
            $bRows = Apply-WhitelistToRows -Rows @($Before.sezioni.$nome) -SectionName $nome
        }
        if ($After.sezioni -and $After.sezioni.PSObject.Properties[$nome]) {
            $aRows = Apply-WhitelistToRows -Rows @($After.sezioni.$nome) -SectionName $nome
        }

        $d = Get-DiffRows -Before @($bRows) -After @($aRows) -Chiave $cfg.Chiave -Confronta $cfg.Confronta

        $added = @($d.Added | Sort-Object $cfg.Chiave)
        $removed = @($d.Removed | Sort-Object $cfg.Chiave)
        $changed = @($d.Changed | Sort-Object Identificativo, Campo)

        # Map rapido delle righe "Dopo" per verificare il verdetto nelle modifiche
        $afterLookup = @{}
        foreach ($ar in $aRows) {
            $ak = Format-KeyText $ar $cfg.Chiave
            if (-not $afterLookup.ContainsKey($ak)) { $afterLookup[$ak] = $ar }
        }

        # --- Allarmi (solo novita' significative e deduplicate) ---
        if ($nome -eq "connessioni") {
            $connGroups = [ordered]@{}
            foreach ($r in $added) {
                $v = if ($r.PSObject.Properties["Verdetto"]) { [string]$r.Verdetto } else { "" }
                if (-not (Test-Flagged $v)) { continue }
                $gk = ("{0}|{1}|{2}" -f $r.Processo, $r.Percorso, $v)
                if (-not $connGroups.Contains($gk)) { $connGroups[$gk] = New-Object System.Collections.Generic.List[object] }
                $connGroups[$gk].Add($r)
            }
            foreach ($gk in $connGroups.Keys) {
                $grp = $connGroups[$gk]
                $first = $grp[0]
                if ($grp.Count -eq 1) {
                    Add-Alarm $alarms $seen (Format-AlarmLine "Nuovo - $($cfg.Titolo):" $first $cfg)
                } else {
                    $sample = @($grp | Select-Object -First 2 | ForEach-Object { "$($_.Indirizzo_remoto):$($_.Porta_remota)" }) -join ", "
                    Add-Alarm $alarms $seen ("- [$($first.Verdetto)] Nuovo - $($cfg.Titolo): $($first.Processo) -> $($grp.Count) connessioni esterne (es. $sample) ($($first.Percorso))")
                }
            }
        } else {
            foreach ($r in $added) {
                $v = ""
                if ($r.PSObject.Properties["Verdetto"]) { $v = [string]$r.Verdetto }
                $includi = $false
                if ($cfg.Allarme -eq "tutti") { $includi = $true }
                elseif ($cfg.Allarme -eq "nonok") {
                    if (Test-Flagged $v) { $includi = $true }
                    elseif ($nome -eq "tracce" -and ($r.Tipo -eq "Defender" -or $r.Tipo -eq "Hosts")) { $includi = $true }
                }
                if ($includi) { Add-Alarm $alarms $seen (Format-AlarmLine "Nuovo - $($cfg.Titolo):" $r $cfg) }
            }
        }

        foreach ($ch in $changed) {
            if ($cfg.Allarme -eq "nessuno") { continue }
            $includiMod = ($cfg.Allarme -eq "tutti")
            if (-not $includiMod) {
                $rowAfter = $afterLookup[$ch.Identificativo]
                $vAfter = if ($rowAfter -and $rowAfter.PSObject.Properties["Verdetto"]) { [string]$rowAfter.Verdetto } else { "" }
                if (Test-Flagged $vAfter) {
                    $includiMod = $true
                } elseif ($nome -eq "servizi" -and ($ch.Campo -in @("Percorso", "Avvio", "Firma", "Verdetto"))) {
                    $includiMod = $true
                } elseif ($nome -eq "tracce" -and ($ch.Identificativo -like "Defender*" -or $ch.Identificativo -like "Hosts*")) {
                    $includiMod = $true
                }
            }
            if ($includiMod) {
                Add-Alarm $alarms $seen ("- Modificato - $($cfg.Titolo): $($ch.Identificativo) - $($ch.Campo -replace '_', ' '): '$($ch.Prima)' -> '$($ch.Dopo)'")
            }
        }

        if ($cfg.ContainsKey("AllarmeRimosse") -and $cfg.AllarmeRimosse) {
            foreach ($r in $removed) {
                Add-Alarm $alarms $seen (Format-AlarmLine "Rimosso - $($cfg.Titolo):" $r $cfg)
            }
        }

        # --- Riga tabella "In breve" ---
        $short.Add("| $($cfg.Titolo) | $($added.Count) | $($removed.Count) | $($changed.Count) |")

        # --- Sezione di dettaglio ---
        $persistenti = @()
        if ($cfg.ContainsKey("Persistenti") -and $cfg.Persistenti) {
            $persistenti = @($aRows | Where-Object { Test-Flagged ([string]$_.Verdetto) } | Sort-Object $cfg.Chiave)
        }
        if ($added.Count -eq 0 -and $removed.Count -eq 0 -and $changed.Count -eq 0 -and $persistenti.Count -eq 0) { continue }

        $body.Add("## $($cfg.Titolo)")
        $body.Add("")

        if ($added.Count -gt 0) {
            Add-MdTable -Lines $body -Title "Nuovi ($($added.Count))" -Rows $added -Columns $cfg.Colonne
        }
        if ($removed.Count -gt 0) {
            $remCols = @($cfg.Chiave)
            if (($cfg.Colonne -contains "Verdetto") -and ($remCols -notcontains "Verdetto")) { $remCols += "Verdetto" }
            Add-MdTable -Lines $body -Title "Rimossi ($($removed.Count))" -Rows $removed -Columns $remCols
        }
        if ($changed.Count -gt 0) {
            Add-MdTable -Lines $body -Title "Modificati ($($changed.Count))" -Rows $changed -Columns @("Identificativo", "Campo", "Prima", "Dopo")
        }
        if ($persistenti.Count -gt 0) {
            Add-MdTable -Lines $body -Title "Ancora presenti da processi da verificare ($($persistenti.Count))" -Rows $persistenti -Columns $cfg.Colonne
        }
    }

    $short.Add("")

    # --- Risultato ---
    $L = New-Object System.Collections.Generic.List[string]
    foreach ($x in $header) { $L.Add($x) }
    foreach ($x in $short) { $L.Add($x) }

    $L.Add("## Da guardare per prime")
    $L.Add("")
    if ($alarms.Count -eq 0) {
        $L.Add("Nessuna novita' da verificare tra le due fotografie.")
    } else {
        $L.Add("Voci nuove, modificate o ancora presenti che meritano un controllo. L'ordine segue le sezioni del report.")
        $L.Add("")
        foreach ($x in $alarms) { $L.Add($x) }
    }
    $L.Add("")
    $L.Add("Legenda del verdetto: **OK** = firma digitale valida e publisher conosciuto; **DA VERIFICARE** = nessuna firma valida o file in cartelle poco sicure (Temp, Download, AppData) o file non trovato; **SOSPETTO** = nome noto di tool di attivazione, oppure nessuna firma valida in cartella poco sicura; **N/D** = non valutabile.")
    $L.Add("")
    $L.Add("---")
    $L.Add("")
    foreach ($x in $body) { $L.Add($x) }

    $L.Add("---")
    $L.Add("")
    $L.Add("_Confronto generato da stato-sistema.ps1. Una fotografia mostra solo il momento in cui e' stata scattata: connessioni molto brevi possono non comparire in nessuna delle due. Il report e' un aiuto per l'analisi, non un antivirus._")
    $L.Add("")

    return [PSCustomObject]@{ Lines = $L; Alarms = $alarms }
}

# ------------------------------------------------------------
# FOTOGRAFIA (report MD)
# ------------------------------------------------------------

function Build-SnapshotMd {
    param($Snap)

    $L = New-Object System.Collections.Generic.List[string]
    $L.Add("# Fotografia stato sistema - $($Snap.generato)")
    $L.Add("")
    $L.Add("- **Etichetta**: $($Snap.etichetta)")
    $L.Add("- **Computer**: $($Snap.computer) - utente: $($Snap.utente)")
    if ($Snap.amministratore) { $L.Add("- **Esecuzione come amministratore**: si") }
    else { $L.Add("- **Esecuzione come amministratore**: no (alcuni dati possono mancare)") }
    $L.Add("")
    $L.Add("## Riepilogo")
    $L.Add("")
    $L.Add("| Sezione | Totali | OK | Da verificare | Sospetti | N/D |")
    $L.Add("|---|---:|---:|---:|---:|---:|")

    foreach ($nome in $schema.Keys) {
        $rows = @()
        if ($Snap.sezioni -and $Snap.sezioni.PSObject.Properties[$nome]) { $rows = @($Snap.sezioni.$nome) | Where-Object { $null -ne $_ } }
        $c = Get-VerdictCounts -Rows @($rows)
        $L.Add("| $($schema[$nome].Titolo) | $($c.Total) | $($c.Ok) | $($c.DaVerificare) | $($c.Sospetti) | $($c.ND) |")
    }
    $L.Add("")
    $L.Add("Le sezioni _Processi_, _Servizi di Windows_, _Attivita' pianificate_ e _Regole del firewall_ mostrano solo le voci non OK. La fotografia completa e' nel file JSON con lo stesso nome.")
    $L.Add("")

    foreach ($nome in $schema.Keys) {
        $cfg = $schema[$nome]
        $rows = @()
        if ($Snap.sezioni -and $Snap.sezioni.PSObject.Properties[$nome]) { $rows = @($Snap.sezioni.$nome) | Where-Object { $null -ne $_ } }
        $titolo = "$($cfg.Titolo) - $($rows.Count) elementi"
        if ($cfg.Tutte) {
            Add-MdTable -Lines $L -Title $titolo -Rows @($rows | Sort-Object $cfg.Chiave) -Columns $cfg.Colonne
        } else {
            $nonOk = @($rows | Where-Object { Test-Flagged ([string]$_.Verdetto) } | Sort-Object $cfg.Chiave)
            if ($nonOk.Count -gt 0) { $titolo = "$($cfg.Titolo) - voci non OK: $($nonOk.Count) su $($rows.Count)" }
            else { $titolo = "$($cfg.Titolo) - voci non OK: 0 su $($rows.Count)" }
            Add-MdTable -Lines $L -Title $titolo -Rows $nonOk -Columns $cfg.Colonne -Empty "_Nessuna voce da verificare._"
        }
    }

    $L.Add("---")
    $L.Add("")
    $L.Add("_Fotografia generata da stato-sistema.ps1. Solo lettura: nessuna modifica al sistema. Contiene percorsi, indirizzi e nomi del computer: trattala come un file privato._")
    $L.Add("")

    return $L
}

# ------------------------------------------------------------
# SALVATAGGIO
# ------------------------------------------------------------

function Write-TextFile {
    param([string]$Path, [string]$Text)
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function Write-MdFile {
    param([string]$Path, $Lines)
    $arr = @($Lines | ForEach-Object { [string]$_ })
    [System.IO.File]::WriteAllLines($Path, $arr, (New-Object System.Text.UTF8Encoding($false)))
}

# ------------------------------------------------------------
# AZIONI
# ------------------------------------------------------------

function Invoke-Fotografia {
    param([string]$Etichetta)

    $label = ([string]$Etichetta).Trim()
    if ($label -eq "") { $label = "istantanea" }
    $labelSafe = ($label -replace '[^A-Za-z0-9_-]', '_')
    if ($labelSafe -eq "") { $labelSafe = "istantanea" }

    $ora = Get-Date
    $stamp = $ora.ToString("yyyyMMdd_HHmmss")
    $generatedIso = $ora.ToString("yyyy-MM-dd'T'HH:mm:sszzz")

    Write-Host ""
    Write-Host "=== FOTOGRAFIA STATO SISTEMA ===" -ForegroundColor Cyan
    if (-not $isAdmin) { Write-Host "[!] Non amministratore: alcuni dati possono mancare (Prefetch, eventi Defender, percorsi protetti)." -ForegroundColor Yellow }
    Write-Host ""

    Write-Host "  [ 1/10] Processi in esecuzione..." -ForegroundColor DarkGray
    $selProcessi = @(Get-ProcessiData)
    Write-Host "  [ 2/10] Connessioni TCP esterne..." -ForegroundColor DarkGray
    $selConnessioni = @(Get-ConnessioniData)
    Write-Host "  [ 3/10] Porte in ascolto (TCP e UDP)..." -ForegroundColor DarkGray
    $selAscolto = @(Get-AscoltoData)
    Write-Host "  [ 4/10] Servizi di Windows..." -ForegroundColor DarkGray
    $selServizi = @(Get-ServiziData)
    Write-Host "  [ 5/10] Attivita' pianificate..." -ForegroundColor DarkGray
    $selAttivita = @(Get-AttivitaData)
    Write-Host "  [ 6/10] Avvio automatico..." -ForegroundColor DarkGray
    $selAvvio = @(Get-AvvioData)
    Write-Host "  [ 7/10] Registro di sistema..." -ForegroundColor DarkGray
    $selRegistro = @(Get-RegistroData)
    Write-Host "  [ 8/10] Regole del firewall..." -ForegroundColor DarkGray
    $selFirewall = @(Get-FirewallData)
    Write-Host "  [ 9/10] Estensioni del browser..." -ForegroundColor DarkGray
    $selEstensioni = @(Get-EstensioniData)
    Write-Host "  [10/10] Tracce di esecuzione..." -ForegroundColor DarkGray
    $selTracce = @(Get-TracceData)

    $sezioni = [ordered]@{}
    $sezioni["connessioni"] = @($selConnessioni)
    $sezioni["ascolto"]     = @($selAscolto)
    $sezioni["processi"]    = @($selProcessi)
    $sezioni["servizi"]     = @($selServizi)
    $sezioni["attivita"]    = @($selAttivita)
    $sezioni["avvio"]       = @($selAvvio)
    $sezioni["registro"]    = @($selRegistro)
    $sezioni["firewall"]    = @($selFirewall)
    $sezioni["estensioni"]  = @($selEstensioni)
    $sezioni["tracce"]      = @($selTracce)

    $snapshot = [PSCustomObject]@{
        schema         = "stato-sistema/1"
        etichetta      = $label
        generato       = $generatedIso
        computer       = [string]$env:COMPUTERNAME
        utente         = [string]"$env:USERDOMAIN\$env:USERNAME"
        amministratore = [bool]$isAdmin
        sezioni        = [PSCustomObject]$sezioni
    }

    $base = "foto_${stamp}_$labelSafe"
    $jsonPath = Join-Path $photoDir ($base + ".json")
    $mdPath   = Join-Path $photoDir ($base + ".md")

    try {
        $json = ConvertTo-Json -InputObject $snapshot -Depth 6
        Write-TextFile -Path $jsonPath -Text $json
    } catch {
        Write-Host "[!] Impossibile salvare la fotografia JSON: $($_.Exception.Message)" -ForegroundColor Red
        return
    }

    $mdLines = Build-SnapshotMd -Snap $snapshot
    Write-MdFile -Path $mdPath -Lines $mdLines

    Write-Host ""
    Write-Host "Fotografia salvata:" -ForegroundColor Green
    Write-Host "  $mdPath"
    Write-Host "  $jsonPath"
    Write-Host ""

    $cConn = Get-VerdictCounts -Rows $selConnessioni
    $cProc = Get-VerdictCounts -Rows $selProcessi
    $cAsc  = Get-VerdictCounts -Rows $selAscolto
    Write-Host ("  Connessioni esterne: {0} - Porte in ascolto: {1} - Processi: {2}" -f $selConnessioni.Count, $selAscolto.Count, $selProcessi.Count)
    Write-Host ("  Voci non OK - Connessioni: {0} - Porte in ascolto: {1} - Processi: {2}" -f ($cConn.DaVerificare + $cConn.Sospetti), ($cAsc.DaVerificare + $cAsc.Sospetti), ($cProc.DaVerificare + $cProc.Sospetti))
    Write-Host ""
}

function Get-PhotoFiles {
    if (-not (Test-Path -LiteralPath $photoDir)) { return @() }
    return @(Get-ChildItem -LiteralPath $photoDir -Filter "foto_*.json" | Sort-Object Name)
}

function Resolve-PhotoSpec {
    param([string]$Spec)
    $s = ([string]$Spec).Trim().Trim('"')
    if ($s -eq "") { return $null }
    if ($s -match '^\d+$') {
        $lista = @(Get-PhotoFiles)
        $n = [int]$s
        if ($n -ge 1 -and $n -le $lista.Count) { return $lista[$n - 1].FullName }
        return $null
    }
    if (Test-Path -LiteralPath $s) { return (Resolve-Path -LiteralPath $s).Path }
    $c = Join-Path $photoDir $s
    if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
    $c = Join-Path $photoDir ($s + ".json")
    if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
    if ($s -like "*.md") {
        $c = Join-Path $photoDir ($s -replace '\.md$', '.json')
        if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
    }
    return $null
}

function Show-PhotoList {
    $lista = @(Get-PhotoFiles)
    Write-Host ""
    if ($lista.Count -eq 0) {
        Write-Host "  Nessuna fotografia. Lancia prima l'azione 'Fotografa'." -ForegroundColor Yellow
        Write-Host ""
        return
    }
    Write-Host " Fotografie disponibili:"
    for ($i = 0; $i -lt $lista.Count; $i++) {
        $data = ""
        $eti = ""
        try {
            $info = Get-Content -LiteralPath $lista[$i].FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $data = [string]$info.generato
            $eti = [string]$info.etichetta
        } catch { }
        Write-Host ("  [{0}] {1}  ({2})  - {3:N0} KB  [{4}]" -f ($i + 1), $lista[$i].Name, $data, ($lista[$i].Length / 1KB), $eti)
    }
    Write-Host ""
}

function Invoke-Confronto {
    param([string]$SpecPrima, [string]$SpecDopo)

    $lista = @(Get-PhotoFiles)
    if ($lista.Count -lt 2) {
        Write-Host ""
        Write-Host "[!] Servono almeno due fotografie per il confronto. Ne trovate: $($lista.Count)." -ForegroundColor Yellow
        return
    }

    $interattivo = ([string]::IsNullOrWhiteSpace($SpecPrima) -or [string]::IsNullOrWhiteSpace($SpecDopo))
    if ($interattivo) { Show-PhotoList }

    $pathPrima = $null
    $pathDopo = $null

    if ([string]::IsNullOrWhiteSpace($SpecPrima)) {
        $def = $lista.Count - 1
        $ans = Read-Host "Numero della fotografia PRIMA (invio = $def)"
        if ([string]::IsNullOrWhiteSpace($ans)) { $ans = "$def" }
        $pathPrima = Resolve-PhotoSpec $ans
    } else {
        $pathPrima = Resolve-PhotoSpec $SpecPrima
    }

    if ([string]::IsNullOrWhiteSpace($SpecDopo)) {
        $def = $lista.Count
        $ans = Read-Host "Numero della fotografia DOPO (invio = $def)"
        if ([string]::IsNullOrWhiteSpace($ans)) { $ans = "$def" }
        $pathDopo = Resolve-PhotoSpec $ans
    } else {
        $pathDopo = Resolve-PhotoSpec $SpecDopo
    }

    if (-not $pathPrima) { Write-Host "[!] Fotografia PRIMA non trovata." -ForegroundColor Yellow; return }
    if (-not $pathDopo) { Write-Host "[!] Fotografia DOPO non trovata." -ForegroundColor Yellow; return }
    if ($pathPrima -eq $pathDopo) { Write-Host "[!] Hai scelto due volte la stessa fotografia." -ForegroundColor Yellow; return }

    $before = $null
    $after = $null
    try { $before = Get-Content -LiteralPath $pathPrima -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $before = $null }
    try { $after = Get-Content -LiteralPath $pathDopo -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $after = $null }
    if (-not $before) { Write-Host "[!] Impossibile leggere la fotografia PRIMA: $pathPrima" -ForegroundColor Red; return }
    if (-not $after) { Write-Host "[!] Impossibile leggere la fotografia DOPO: $pathDopo" -ForegroundColor Red; return }

    $nomePrima = Split-Path -Leaf $pathPrima
    $nomeDopo = Split-Path -Leaf $pathDopo
    $res = Build-DiffMd -Before $before -After $after -NomePrima $nomePrima -NomeDopo $nomeDopo

    # Un solo report di confronto: si sovrascrive il precedente.
    $outPath = Join-Path $photoDir "confronto_ultimo.md"
    Write-MdFile -Path $outPath -Lines $res.Lines
    Get-ChildItem -LiteralPath $photoDir -Filter "confronto_*.md" -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -ine $outPath } |
        Remove-Item -Force -ErrorAction SilentlyContinue

    Write-Host ""
    Write-Host "=== CONFRONTO ===" -ForegroundColor Cyan
    Write-Host "  PRIMA: $nomePrima"
    Write-Host "  DOPO : $nomeDopo"
    Write-Host ""
    if ($res.Alarms.Count -eq 0) {
        Write-Host "Nessuna novita' da verificare tra le due fotografie." -ForegroundColor Green
    } else {
        Write-Host ("Da guardare per prime: {0} voci" -f $res.Alarms.Count) -ForegroundColor Yellow
        foreach ($a in $res.Alarms) {
            if ($a.StartsWith("- [SOSPETTO")) { Write-Host "  $a" -ForegroundColor Red }
            elseif ($a.StartsWith("- [DA VERIFICARE")) { Write-Host "  $a" -ForegroundColor Yellow }
            else { Write-Host "  $a" }
        }
    }
    Write-Host ""
    Write-Host "Report del confronto salvato:" -ForegroundColor Green
    Write-Host "  $outPath"
    Write-Host ""
}

function Show-Elenco {
    Show-PhotoList
}

# ------------------------------------------------------------
# AVVIO
# ------------------------------------------------------------

if ($Azione -ne "") {
    switch ($Azione.ToLowerInvariant()) {
        "fotografa" { Invoke-Fotografia -Etichetta $Nome }
        "confronta" { Invoke-Confronto -SpecPrima $Prima -SpecDopo $Dopo }
        "elenco"    { Show-Elenco }
        default {
            Write-Host "Azione non valida: '$Azione'. Usa: fotografa, confronta, elenco."
        }
    }
    return
}

while ($true) {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "   STATO SISTEMA - fotografa e confronta" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    if (-not $isAdmin) { Write-Host " [!] Non amministratore: alcuni dati possono mancare." -ForegroundColor Yellow }
    Write-Host "  1) Fotografa lo stato attuale"
    Write-Host "  2) Confronta due fotografie"
    Write-Host "  3) Elenca le fotografie"
    Write-Host "  0) Esci"
    Write-Host ""
    $scelta = Read-Host "Scelta"
    switch ($scelta.Trim()) {
        "1" {
            $eti = Read-Host "Etichetta per questa fotografia, per esempio 'prima' o 'dopo' (invio = solo data e ora)"
            Invoke-Fotografia -Etichetta $eti
            Read-Host "Premi INVIO per tornare al menu" | Out-Null
        }
        "2" {
            Invoke-Confronto -SpecPrima "" -SpecDopo ""
            Read-Host "Premi INVIO per tornare al menu" | Out-Null
        }
        "3" {
            Show-Elenco
            Read-Host "Premi INVIO per tornare al menu" | Out-Null
        }
        "0" { return }
        default { Write-Host "Scelta non valida." -ForegroundColor Yellow }
    }
}
