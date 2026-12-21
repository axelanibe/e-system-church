$ErrorActionPreference = 'Continue'
function Etape($nom) {
  Write-Host "::notice::ETAPE $nom"
  if ($env:GITHUB_STEP_SUMMARY) { Add-Content $env:GITHUB_STEP_SUMMARY "ETAPE $nom" }
}
trap {
  Write-Host "::error::TRAP $_"
  if ($env:GITHUB_STEP_SUMMARY) { Add-Content $env:GITHUB_STEP_SUMMARY "ERREUR $_" }
  throw
}
$ffmpeg = Join-Path $PWD 'packaging\ffmpeg-windows\bin\ffmpeg.exe'
if (-not (Test-Path $ffmpeg)) { throw 'ffmpeg.exe absent' }
Etape 'licence'
$licence = & $ffmpeg -hide_banner -L 2>&1 | Out-String
# FFmpeg affiche le nom complet, pas toujours l'acronyme LGPL.
if ($licence -notmatch 'LGPL|Lesser General Public License') {
  throw 'Licence LGPL absente'
}
$licenceFichier = Join-Path $PWD 'packaging\ffmpeg-windows\COPYING.LGPLv2.1'
if (-not (Test-Path $licenceFichier)) { throw 'Fichier licence LGPL absent' }
Etape 'buildconf'
$conf = & $ffmpeg -hide_banner -buildconf 2>&1 | Out-String
foreach ($interdit in @('--enable-gpl','--enable-nonfree','libx264','libx265','fdk-aac')) {
  if ($conf -match [regex]::Escape($interdit)) { throw "Composant interdit $interdit" }
}
Etape 'filtres'
$filtres = & $ffmpeg -hide_banner -filters 2>&1 | Out-String
foreach ($requis in @('ddagrab','gfxcapture','overlay','hwdownload')) {
  if ($filtres -notmatch $requis) { throw "Filtre absent $requis" }
}
Etape 'muxers'
$muxers = & $ffmpeg -hide_banner -muxers 2>&1 | Out-String
foreach ($requis in @('tee','fifo','flv')) {
  if ($muxers -notmatch "(?m)^\s*E\s+$requis\s") { throw "Muxer absent $requis" }
}
Etape 'devices'
$devices = & $ffmpeg -hide_banner -devices 2>&1 | Out-String
foreach ($requis in @('dshow','gdigrab','lavfi')) {
  if ($devices -notmatch $requis) { throw "Device absent $requis" }
}
Etape 'protocoles'
$protocoles = & $ffmpeg -hide_banner -protocols 2>&1 | Out-String
if ($protocoles -notmatch 'rtmps') { throw 'RTMPS absent' }
Etape 'encodeurs'
$encodeurs = & $ffmpeg -hide_banner -encoders 2>&1 | Out-String
if ($encodeurs -notmatch 'h264_mf') { throw 'h264_mf absent' }
Etape 'decodeurs'
$decodeurs = & $ffmpeg -hide_banner -decoders 2>&1 | Out-String
foreach ($requis in @('wrapped_avframe','pcm_u8')) {
  if ($decodeurs -notmatch $requis) { throw "Décodeur absent $requis" }
}
Etape 'h264'
& $ffmpeg -hide_banner -loglevel error -f lavfi -i 'testsrc2=size=640x360:rate=30' -f lavfi -i 'sine=frequency=1000:sample_rate=44100' -t 2 -c:v h264_mf -hw_encoding 0 -b:v 1500k -pix_fmt yuv420p -c:a aac -f null -
if ($LASTEXITCODE -ne 0) { throw "Test h264_mf échoué code $LASTEXITCODE" }
Write-Host 'FFmpeg LGPL Windows vérifié'

# Commande direct complète, tee double destination fifo.
# Échappement double fifo_options, sinon Option not found.
Etape 'tee'
$tmp = Join-Path $env:TEMP 'esc-direct-verify'
New-Item -ItemType Directory -Force $tmp | Out-Null
$f1 = Join-Path $tmp 'direct1.flv'
$f2 = Join-Path $tmp 'direct2.flv'
Remove-Item $f1,$f2 -ErrorAction SilentlyContinue
Push-Location $tmp
$tee = "[f=flv:flvflags=no_duration_filesize:onfail=ignore:use_fifo=1:fifo_options=queue_size=600\\:drop_pkts_on_overflow=1]direct1.flv|[f=flv:flvflags=no_duration_filesize:onfail=ignore:use_fifo=1:fifo_options=queue_size=600\\:drop_pkts_on_overflow=1]direct2.flv"
$sortieDirect = & $ffmpeg -hide_banner -loglevel warning -y -f lavfi -i 'testsrc2=size=1280x720:rate=30' -f lavfi -i 'anullsrc=channel_layout=stereo:sample_rate=44100' -t 2 -filter_complex '[0:v]fps=30,scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2,setsar=1,format=yuv420p[v];[1:a]aresample=44100:async=1:first_pts=0,aformat=sample_fmts=fltp:channel_layouts=stereo[a]' -map '[v]' -map '[a]' -r 30 -c:v h264_mf -hw_encoding 0 -b:v 4000k -minrate 4000k -maxrate 4000k -bufsize 8000k -g 60 -keyint_min 60 -pix_fmt yuv420p -c:a aac -b:a 128k -ar 44100 -ac 2 -f tee $tee 2>&1 | Out-String
Write-Host $sortieDirect
if ($env:GITHUB_STEP_SUMMARY) { Add-Content $env:GITHUB_STEP_SUMMARY $sortieDirect }
if ($LASTEXITCODE -ne 0) { Write-Host "::error::TEE code=$LASTEXITCODE $sortieDirect"; throw "Test direct tee échoué" }
foreach ($f in @($f1,$f2)) {
  if (-not (Test-Path $f) -or (Get-Item $f).Length -lt 10000) {
    throw "Sortie direct tee vide $f"
  }
}
Pop-Location
Write-Host 'Commande direct tee fifo vérifiée'
