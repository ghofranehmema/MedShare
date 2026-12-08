# Valide (compte pharmacien de demo) les medicaments de demonstration en attente.
param([string]$Base = "http://localhost:8080/api")
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\lib\api.ps1"
$cfg = Read-DotEnv
$data = Get-Content (Join-Path $PSScriptRoot "demo-donations.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$names = @($data.medications | ForEach-Object { $_.name })
$rx = @{ "Augmentin" = $true }
$login = Invoke-Api POST "$Base/auth/login/" @{ email = "pharmacien@demo.tn"; password = $cfg["MEDSHARE_DEMO_PASSWORD"] }
if ($login.Status -ne 200) { throw "Connexion pharmacien impossible ($($login.Status))" }
$tok = $login.Body.access
$q = (Invoke-Api GET "$Base/medications/review-queue/" $null $tok).Body
$rows = if ($q.results) { $q.results } else { $q }
$checks = @{ amm_tunisie = $true; emballage_intact = $true; peremption_conforme = $true; hors_listes_exclues = $true }
foreach ($m in $rows) {
    if ($names -notcontains $m.name) { continue }
    $r = Invoke-Api POST "$Base/medications/$($m.id)/validate/" @{ checks = $checks; requires_prescription = [bool]$rx[$m.name]; note = "Boite scellee et conforme" } $tok
    Write-Host "  $($m.name) : $($r.Status)"
}
Write-Host "Termine."
