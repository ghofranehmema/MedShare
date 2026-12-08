# Publie des dons de demonstration (medicaments + equipements) avec de vraies photos,
# au nom des comptes donateurs existants, via l'API de l'application (gateway :8080).
# Prerequis : application lancee, scripts\fetch-demo-photos.ps1 execute.
# Usage : powershell -ExecutionPolicy Bypass -File scripts\seed-real-donations.ps1
param([string]$Base = "http://localhost:8080/api")
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\lib\api.ps1"
$cfg = Read-DotEnv
$photoDir = Join-Path $PSScriptRoot "demo-photos"
$data = Get-Content (Join-Path $PSScriptRoot "demo-donations.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$marker = Join-Path $photoDir ".seeded"
if (Test-Path $marker) { Write-Host "Dons deja publies (supprimer scripts\demo-photos\.seeded pour recommencer)."; exit 0 }

# Envoi multipart : chaque valeur passe par un fichier UTF-8 (accents preserves avec curl.exe).
$utf8 = New-Object Text.UTF8Encoding $false
function Send-Donation($Url, $Fields, [string[]]$Photos, $Token) {
    $tmpFiles = @(); $out = [IO.Path]::GetTempFileName()
    $cargs = @("-s", "-o", $out, "-w", "%{http_code}", "-X", "POST", "-H", "Authorization: Bearer $Token")
    foreach ($k in $Fields.Keys) {
        $f = [IO.Path]::GetTempFileName(); [IO.File]::WriteAllText($f, [string]$Fields[$k], $utf8); $tmpFiles += $f
        $cargs += @("-F", "$k=<$f")
    }
    foreach ($p in $Photos) { $cargs += @("-F", "photos=@$p;type=image/jpeg") }
    $cargs += $Url
    $code = & curl.exe @cargs
    $text = [IO.File]::ReadAllText($out, [Text.Encoding]::UTF8)
    Remove-Item $out; $tmpFiles | ForEach-Object { Remove-Item $_ }
    return @{ Status = [int]$code; Text = $text }
}
function Get-Photos($item) {
    if ($item.photos) { return @($item.photos | ForEach-Object { Join-Path $photoDir $_ }) }
    return @(Get-ChildItem $photoDir -Filter "$($item.key)-*.jpg" | Sort-Object Name | Select-Object -First 3 | ForEach-Object { $_.FullName })
}

Write-Host "Recherche des comptes donateurs..."
$admin = (Invoke-Api POST "$Base/auth/login/" @{ email = $cfg["MEDSHARE_ADMIN_EMAIL"]; password = $cfg["MEDSHARE_ADMIN_PASSWORD"] }).Body.access
if (-not $admin) { throw "Connexion administrateur impossible (verifier MEDSHARE_ADMIN_* dans .env)" }
$list = (Invoke-Api GET "$Base/auth/users/?role=DONOR" $null $admin).Body.results | Where-Object { $_.status -eq "ACTIVE" }
$donors = @()
foreach ($u in $list) {
    $login = Invoke-Api POST "$Base/auth/login/" @{ email = $u.email; password = $cfg["MEDSHARE_DEMO_PASSWORD"] }
    if ($login.Status -eq 200) {
        $gov = if ($login.Body.user.governorate) { $login.Body.user.governorate } else { "Tunis" }
        $donors += @{ Email = $u.email; Name = "$($u.first_name) $($u.last_name)"; Gov = $gov; Access = $login.Body.access }
        Write-Host "  [OK] $($u.first_name) $($u.last_name) <$($u.email)> - $gov"
    } else { Write-Host "  [--] $($u.email) : mot de passe different, compte ignore" }
}
Write-Host "  $($list.Count) donateur(s) actif(s), $($donors.Count) utilisable(s)."
if ($donors.Count -eq 0) { throw "Aucun compte donateur utilisable." }

$i = 0; $ok = 0
Write-Host "`nMedicaments (statut SOUMIS, en attente du pharmacien)..."
foreach ($m in $data.medications) {
    $d = $donors[$i++ % $donors.Count]
    $f = [ordered]@{ name = $m.name; dci = $m.dci; dosage = $m.dosage; form = $m.form; quantity = $m.quantity; lot_number = $m.lot_number;
                     expiry_date = $m.expiry_date; packaging_intact = "true"; requires_cold_chain = "false"; governorate = $d.Gov;
                     description = $m.description; donor_attestation = "true" }
    $r = Send-Donation "$Base/medications/" $f (Get-Photos $m) $d.Access
    if ($r.Status -eq 201) { $ok++; Write-Host "  [OK] $($m.key) - $($d.Name)" -ForegroundColor Green } else { Write-Host "  [ECHEC $($r.Status)] $($m.key) : $($r.Text)" -ForegroundColor Red }
}
Write-Host "`nEquipements (publies directement, statut DISPONIBLE)..."
foreach ($e in $data.equipment) {
    $d = $donors[$i++ % $donors.Count]
    $f = [ordered]@{ title = $e.title; category = $e.category; condition = $e.condition; governorate = $d.Gov; description = $e.description; donor_attestation = "true" }
    $r = Send-Donation "$Base/equipment/" $f (Get-Photos $e) $d.Access
    if ($r.Status -eq 201) { $ok++; Write-Host "  [OK] $($e.key) - $($d.Name)" -ForegroundColor Green } else { Write-Host "  [ECHEC $($r.Status)] $($e.key) : $($r.Text)" -ForegroundColor Red }
}
if ($ok -gt 0) { Set-Content $marker (Get-Date -Format s) }
Write-Host "`n$ok don(s) publie(s)." -ForegroundColor Green
