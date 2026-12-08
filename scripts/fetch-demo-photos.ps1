# Telecharge de vraies photos libres de droits (Wikimedia Commons) pour les dons de demonstration.
# Resultat : scripts\demo-photos\<cle>-<n>.jpg + credits.csv (auteur, licence, source).
# Usage : powershell -ExecutionPolicy Bypass -File scripts\fetch-demo-photos.ps1
$ErrorActionPreference = "Stop"
$out = Join-Path $PSScriptRoot "demo-photos"
New-Item -ItemType Directory -Force -Path $out | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ua = "MedShareDemo/1.0 (educational demo; low volume) PowerShell/5.1"
Add-Type -AssemblyName System.Drawing
function Save-Resized($src, $dst) {
    $img = [Drawing.Image]::FromFile($src)
    $ratio = [Math]::Min(1.0, 1200.0 / [Math]::Max($img.Width, $img.Height))
    $w = [int]($img.Width * $ratio); $h = [int]($img.Height * $ratio)
    $bmp = New-Object Drawing.Bitmap $w, $h
    $g = [Drawing.Graphics]::FromImage($bmp); $g.InterpolationMode = "HighQualityBicubic"; $g.DrawImage($img, 0, 0, $w, $h)
    $bmp.Save($dst, [Drawing.Imaging.ImageFormat]::Jpeg); $g.Dispose(); $bmp.Dispose(); $img.Dispose()
}
$items = [ordered]@{
    "doliprane"   = "Doliprane"
    "efferalgan"  = "Efferalgan"
    "augmentin"   = "Augmentin"
    "ventoline"   = "Ventolin inhaler"
    "smecta"      = "Smecta"
    "spasfon"     = "Spasfon"
    "gaviscon"    = "Gaviscon"
    "fauteuil"    = "folding wheelchair"
    "bequilles"   = "crutches pair"
    "deambulateur"= "rollator walker"
    "lit"         = "hospital bed"
    "tensiometre" = "digital blood pressure monitor"
    "aerosol"     = "nebulizer machine"
    "canne"       = "walking cane"
}
$credits = @()
$csv = Join-Path $out "credits.csv"
if (Test-Path $csv) { $credits = @(Import-Csv $csv) }
foreach ($key in $items.Keys) {
    if (Test-Path (Join-Path $out "$key-1.jpg")) { Write-Host "  $key : deja present"; continue }
    $q = [uri]::EscapeDataString($items[$key])
    $api = "https://api.openverse.org/v1/images/?q=$q&source=flickr&page_size=8&mature=false"
    try { $r = Invoke-RestMethod -Uri $api -UserAgent $ua } catch { Write-Host "  $key : recherche impossible ($($_.Exception.Message))"; Start-Sleep -Seconds 5; continue }
    $n = 0
    foreach ($p in $r.results) {
        if ($p.filetype -and $p.filetype -ne "jpg" -and $p.filetype -ne "jpeg") { continue }
        $file = Join-Path $out ("{0}-{1}.jpg" -f $key, ($n + 1))
        try {
            $raw = "$file.orig"
            Invoke-WebRequest -Uri $p.url -OutFile $raw -UserAgent $ua -UseBasicParsing -TimeoutSec 60
            Save-Resized $raw $file; Remove-Item $raw -ErrorAction SilentlyContinue
        } catch { Write-Host "    image ignoree : $($_.Exception.Message)"; Remove-Item "$file.orig" -ErrorAction SilentlyContinue; continue }
        $n++
        $credits += [pscustomobject]@{ photo = (Split-Path $file -Leaf); titre = $p.title; auteur = $p.creator; licence = "$($p.license) $($p.license_version)"; source = $p.foreign_landing_url }
        if ($n -ge 3) { break }
        Start-Sleep -Seconds 1
    }
    Write-Host "  $key : $n photo(s)"
    Start-Sleep -Seconds 3
}
$credits | Export-Csv -Path (Join-Path $out "credits.csv") -NoTypeInformation -Encoding UTF8
Write-Host "`nPhotos enregistrees dans $out" -ForegroundColor Green
