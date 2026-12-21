$ErrorActionPreference = 'Continue'
$ffmpeg = Join-Path $PWD 'packaging\ffmpeg-windows\bin\ffmpeg.exe'
if (-not (Test-Path $ffmpeg)) { throw 'ffmpeg.exe absent' }
$licence = & $ffmpeg -hide_banner -L 2>&1 | Out-String
# FFmpeg affiche le nom complet, pas toujours l'acronyme LGPL.
if ($licence -notmatch 'LGPL|Lesser General Public License') {
  throw 'Licence LGPL absente'
}
$licenceFichier = Join-Path $PWD 'packaging\ffmpeg-windows\COPYING.LGPLv2.1'
if (-not (Test-Path $licenceFichier)) { throw 'Fichier licence LGPL absent' }
$conf = & $ffmpeg -hide_banner -buildconf 2>&1 | Out-String
foreach ($interdit in @('--enable-gpl','--enable-nonfree','libx264','libx265','fdk-aac')) {
  if ($conf -match [regex]::Escape($interdit)) { throw "Composant interdit $interdit" }
}
$filtres = & $ffmpeg -hide_banner -filters 2>&1 | Out-String
foreach ($requis in @('ddagrab','gfxcapture','overlay')) {
  if ($filtres -notmatch $requis) { throw "Filtre absent $requis" }
}
$protocoles = & $ffmpeg -hide_banner -protocols 2>&1 | Out-String
if ($protocoles -notmatch 'rtmps') { throw 'RTMPS absent' }
$encodeurs = & $ffmpeg -hide_banner -encoders 2>&1 | Out-String
if ($encodeurs -notmatch 'h264_mf') { throw 'h264_mf absent' }
$decodeurs = & $ffmpeg -hide_banner -decoders 2>&1 | Out-String
if ($decodeurs -notmatch 'wrapped_avframe') { throw 'wrapped_avframe absent' }
& $ffmpeg -hide_banner -loglevel error -f lavfi -i 'testsrc2=size=640x360:rate=30' -f lavfi -i 'sine=frequency=1000:sample_rate=44100' -t 2 -c:v h264_mf -hw_encoding 0 -b:v 1500k -pix_fmt yuv420p -c:a aac -f null -
if ($LASTEXITCODE -ne 0) { throw "Test h264_mf échoué code $LASTEXITCODE" }
Write-Host 'FFmpeg LGPL Windows vérifié'
