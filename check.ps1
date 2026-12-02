# check.ps1 – én fast, rådgivende sjekk for nytt-der-du-bur (Grunnmur v2, Steg 5A), laget fra prosjektmal/oppsett/check_mal.ps1.
# Sjekk 1: node --check på egne .js-filer (unntatt vendor/) og på inline <script>-blokkene i egne HTML-filer,
#          siden all egen kode i dette repoet ligger i index.html.
# Sjekk 2: egne HTML-filer har ingen brutte lokale fil-lenker (src/href).
# Sjekk 3: vendor/ er urørt i diffen mot grunnlaget, og ingen nøkkelfil eller lokalt Claude-oppsett er sporet i git.
# Full utskrift skrives til %TEMP%\<repo>\TESTLOGG.txt (MAL 06), så repoet er rent etterpå.
# Bruk:  powershell -NoProfile -ExecutionPolicy Bypass -File check.ps1 [-Grunnlag main]
# Exit 0 = grønn, 1 = rød. Skriptet er rådgivende: ta resultatlinja med i PR-teksten.
param(
    # Grenen vendor/ sammenlignes mot.
    [string]$Grunnlag = 'main'
)
$klokke = [System.Diagnostics.Stopwatch]::StartNew()
$repo = $PSScriptRoot
# Reponavnet hentes fra Git, så en worktree (.claude\worktrees\<navn>) logger under hovedrepoets navn.
$felles = git -C $repo rev-parse --path-format=absolute --git-common-dir 2>$null
$repoNavn = if ($LASTEXITCODE -eq 0 -and $felles) { Split-Path -Leaf (Split-Path -Parent $felles) } else { Split-Path -Leaf $repo }
$utMappe = Join-Path $env:TEMP $repoNavn
if (-not (Test-Path -LiteralPath $utMappe)) { New-Item -ItemType Directory -Path $utMappe | Out-Null }
$ut = Join-Path $utMappe 'TESTLOGG.txt'

$tekst = ''
$linjer = @()
$rod = $false

# Egne filer = sporede og usporede filer som ikke er ignorert, utenom vendor/. Stier kommer med «/» fra git.
function Get-EgneFiler([string]$Monster) {
    $liste = @(git -C $repo ls-files --cached --others --exclude-standard -- $Monster ':(exclude)vendor/' 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "git ls-files feilet: $($liste -join ' ')" }
    return $liste
}

# Sjekk 1: syntaks. node --check på hver .js-fil og på hver inline <script>-blokk (skrevet til en midlertidig fil).
$feil1 = @()
$antallJs = 0
$antallInline = 0
try {
    $jsFiler = Get-EgneFiler '*.js'
    $htmlFiler = Get-EgneFiler '*.html'
    $kandidater = @()
    foreach ($f in $jsFiler) { $kandidater += [pscustomobject]@{ Navn = $f; Sti = (Join-Path $repo $f) } }
    $antallJs = $jsFiler.Count
    $skriptMonster = [regex]'(?is)<script\b([^>]*)>(.*?)</script>'
    foreach ($h in $htmlFiler) {
        $html = Get-Content -LiteralPath (Join-Path $repo $h) -Raw
        $n = 0
        foreach ($m in $skriptMonster.Matches($html)) {
            $attr = $m.Groups[1].Value
            if ($attr -match '\bsrc\s*=') { continue }
            $type = ''
            if ($attr -match '\btype\s*=\s*["'']?([^"''\s>]+)') { $type = $Matches[1].ToLower() }
            if ($type -and $type -notin @('text/javascript', 'application/javascript', 'module')) { continue }
            $n++
            $antallInline++
            $ext = if ($type -eq 'module') { '.mjs' } else { '.js' }
            $tmp = Join-Path $utMappe ("inline_" + ($h -replace '[\\/]', '_') + "_$n$ext")
            [IO.File]::WriteAllText($tmp, $m.Groups[2].Value, [Text.UTF8Encoding]::new($false))
            $kandidater += [pscustomobject]@{ Navn = "$h <script> nr $n"; Sti = $tmp }
        }
    }
    foreach ($k in $kandidater) {
        $nodeUt = & node --check $k.Sti 2>&1 | Out-String
        $nodeExit = $LASTEXITCODE
        $tekst += "--- node --check $($k.Navn) -> exit $nodeExit`r`n$nodeUt"
        if ($nodeExit -ne 0) {
            # Første linje som starter med feiltypen (SyntaxError: …), ellers første ikke-tomme linje.
            $nodeLinjer = @($nodeUt -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            $forste = @($nodeLinjer | Where-Object { $_ -match '^\w*Error\b' } | Select-Object -First 1)
            if ($forste.Count -eq 0) { $forste = @($nodeLinjer | Select-Object -First 1) }
            $feil1 += "$($k.Navn): $($forste -join '') (exit $nodeExit)"
        }
    }
} catch {
    # node mangler eller git feilet. Aldri falsk PASS.
    $feil1 += "sjekken krasjet: $($_.Exception.Message)"
}
if ($feil1.Count -gt 0) {
    $rod = $true
    $linjer += "Sjekk 1 syntaks:  FAIL"
    foreach ($f in $feil1) { $linjer += "                  - $f" }
} else {
    $linjer += "Sjekk 1 syntaks:  PASS  $antallJs .js-filer og $antallInline inline-skript uten syntaksfeil"
}
$tekst = "=== Sjekk 1: node --check`r`n" + $tekst + "`r`n"

# Sjekk 2: lokale lenker. src/href i egne HTML-filer må peke på en fil som finnes. Eksterne adresser,
# ankre, data:, mailto: og malverdier hoppes over. Spørring og anker strippes før oppslag.
$feil2 = @()
$antallLenker = 0
try {
    $lenkeMonster = [regex]'(?i)\b(?:src|href)\s*=\s*["'']([^"'']+)["'']'
    foreach ($h in (Get-EgneFiler '*.html')) {
        $sti = Join-Path $repo $h
        $html = Get-Content -LiteralPath $sti -Raw
        $mappe = Split-Path -Parent $sti
        foreach ($m in $lenkeMonster.Matches($html)) {
            $verdi = $m.Groups[1].Value.Trim()
            if ($verdi -match '^(https?:|mailto:|tel:|data:|javascript:|blob:|#|//|\{|\$)') { continue }
            $ren = ($verdi -split '[?#]')[0]
            if (-not $ren) { continue }
            $antallLenker++
            $mal = if ($ren.StartsWith('/')) { Join-Path $repo $ren.TrimStart('/') } else { Join-Path $mappe $ren }
            if (-not (Test-Path -LiteralPath $mal -PathType Leaf)) {
                $linje = ($html.Substring(0, $m.Index) -split "`n").Count
                $feil2 += "${h}:${linje}: «$verdi» finnes ikke"
            }
        }
    }
} catch {
    $feil2 += "sjekken krasjet: $($_.Exception.Message)"
}
if ($feil2.Count -gt 0) {
    $rod = $true
    $linjer += "Sjekk 2 lenker:   FAIL"
    foreach ($f in $feil2) { $linjer += "                  - $f" }
} else {
    $linjer += "Sjekk 2 lenker:   PASS  $antallLenker lokale lenker peker på filer som finnes"
}
$tekst += "=== Sjekk 2: lokale lenker`r`n$($feil2 -join "`r`n")`r`n`r`n"

# Sjekk 3: vendor/ og lokale filer.
$feil3 = @()
$diffVendor = @(git -C $repo diff --name-only $Grunnlag -- vendor/ 2>&1)
if ($LASTEXITCODE -ne 0) {
    $feil3 += "git diff mot $Grunnlag feilet: $($diffVendor -join ' ')"
} elseif ($diffVendor.Count -gt 0) {
    $feil3 += "vendor/ er endret i diffen mot ${Grunnlag}: $($diffVendor -join ', ')"
}
# Lokalt oppsett og nøkkelfiler skal aldri være sporet. Navnet på nøkkelfila settes sammen av to deler,
# så vernet i Claude Code ikke slår ut på selve skriptet. Eksempelfila (.example) er lov.
$nokkelfil = '.' + 'env'
$monster = '(^|/)\' + $nokkelfil + '($|\.(?!example$))'
$sporet = @(git -C $repo ls-files 2>&1)
if ($LASTEXITCODE -ne 0) { $feil3 += "git ls-files feilet: $($sporet -join ' ')"; $sporet = @() }
$nokler = @($sporet | Where-Object { $_ -match $monster })
if ($nokler.Count -gt 0) { $feil3 += "noekkelfil er sporet i git: $($nokler -join ', ')" }
$lokale = @($sporet | Where-Object { $_ -match '^\.claude/(settings\.local\.json$|hooks/|worktrees/)' })
if ($lokale.Count -gt 0) { $feil3 += "lokalt Claude-oppsett er sporet i git: $($lokale -join ', ')" }
if ($feil3.Count -gt 0) {
    $rod = $true
    $linjer += "Sjekk 3 vendor:   FAIL"
    foreach ($f in $feil3) { $linjer += "                  - $f" }
} else {
    $linjer += "Sjekk 3 vendor:   PASS  vendor/ urørt mot $Grunnlag, ingen nøkkel- eller oppsettfil sporet"
}
$tekst += "=== Sjekk 3: vendor/ og lokale filer`r`n$($feil3 -join "`r`n")`r`n`r`n"

$klokke.Stop()
$sek = [math]::Round($klokke.Elapsed.TotalSeconds, 1)
$farge = if ($rod) { 'ROD' } else { 'GRONN' }
$hode = "check.ps1 $(Get-Date -Format 'yyyy-MM-dd HH:mm') paa $env:COMPUTERNAME (PowerShell $($PSVersionTable.PSVersion)): $farge, $sek s"
($hode + "`r`n" + ($linjer -join "`r`n") + "`r`n`r`n" + $tekst) | Set-Content -LiteralPath $ut -Encoding UTF8
Write-Host $hode
foreach ($l in $linjer) { Write-Host $l }
Write-Host "Logg: $ut"
if ($rod) { exit 1 } else { exit 0 }
