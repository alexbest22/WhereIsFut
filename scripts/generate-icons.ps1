# Gera os ícones do Android e da web a partir da arte original em favicon/.
#
# Uso (na raiz do projeto, Windows PowerShell):
#   powershell -ExecutionPolicy Bypass -File scripts/generate-icons.ps1
#
# Arte original: favicon/jpg icon.jpg (2048 x 2048, fundo #0F162A). O escudo
# ocupa um raio de ~29 % do lado a partir do centro, dentro da área segura do
# ícone adaptativo do Android (33/108 = 30,6 %) e do ícone "maskable" da web
# (40 %). Os ícones quadrados usam um recorte mais fechado para ampliar o logo.
#
# favicon.ico, favicon-32x32.png e apple-touch-icon.png vêm prontos em favicon/
# e são copiados sem alteração.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$sourcePath = Join-Path $root 'favicon\jpg icon.jpg'
$backgroundColor = '#0F162A'

# Recortes quadrados (x, y, lado) na arte de 2048 px.
$fullCrop = @(0, 0, 2048)          # imagem inteira: ícone adaptativo do Android
$tightCrop = @(430, 402, 1240)     # escudo com ~85 % do quadro: ícones sem máscara
$maskableCrop = @(230, 202, 1640)  # escudo dentro do círculo de 40 %: web maskable

function Get-Resized([System.Drawing.Image]$image, [int[]]$crop, [int]$size) {
  # Reduz pela metade até chegar perto do tamanho final, evitando serrilhado
  # nas reduções grandes (2048 -> 48 px).
  $current = New-Object System.Drawing.Bitmap $crop[2], $crop[2], ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($current)
  $g.DrawImage($image, (New-Object System.Drawing.Rectangle 0, 0, $crop[2], $crop[2]), $crop[0], $crop[1], $crop[2], $crop[2], [System.Drawing.GraphicsUnit]::Pixel)
  $g.Dispose()
  while ($true) {
    $next = [Math]::Max($size, [int][Math]::Floor($current.Width / 2))
    if ($current.Width -le $size) { break }
    if ($current.Width / 2 -lt $size) { $next = $size }
    $bitmap = New-Object System.Drawing.Bitmap $next, $next, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bitmap)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $attributes = New-Object System.Drawing.Imaging.ImageAttributes
    $attributes.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
    $g.DrawImage($current, (New-Object System.Drawing.Rectangle 0, 0, $next, $next), 0, 0, $current.Width, $current.Height, [System.Drawing.GraphicsUnit]::Pixel, $attributes)
    $g.Dispose(); $attributes.Dispose(); $current.Dispose()
    $current = $bitmap
  }
  return $current
}

function Save-Icon([System.Drawing.Image]$image, [int[]]$crop, [int]$size, [string]$relativePath) {
  $target = Join-Path $root $relativePath
  New-Item -ItemType Directory -Force (Split-Path -Parent $target) | Out-Null
  $bitmap = Get-Resized $image $crop $size
  $bitmap.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
  $bitmap.Dispose()
  Write-Output ("{0,4} px  {1}" -f $size, $relativePath)
}

$source = [System.Drawing.Image]::FromFile($sourcePath)
try {
  if ($source.Width -ne 2048 -or $source.Height -ne 2048) {
    throw 'A arte original deve ter 2048 x 2048 px. Ajuste os recortes do script se ela mudar.'
  }

  # Android: ícone tradicional (48 dp) e camada do ícone adaptativo (108 dp).
  $densities = [ordered]@{ mdpi = 1; hdpi = 1.5; xhdpi = 2; xxhdpi = 3; xxxhdpi = 4 }
  foreach ($density in $densities.GetEnumerator()) {
    $dir = "android\app\src\main\res\mipmap-$($density.Key)"
    Save-Icon $source $tightCrop ([int](48 * $density.Value)) "$dir\ic_launcher.png"
    Save-Icon $source $fullCrop ([int](108 * $density.Value)) "$dir\ic_launcher_foreground.png"
  }

  # Web: ícones do manifesto.
  Save-Icon $source $tightCrop 192 'web\icons\Icon-192.png'
  Save-Icon $source $tightCrop 512 'web\icons\Icon-512.png'
  Save-Icon $source $maskableCrop 192 'web\icons\Icon-maskable-192.png'
  Save-Icon $source $maskableCrop 512 'web\icons\Icon-maskable-512.png'
} finally {
  $source.Dispose()
}

# Web: arquivos prontos fornecidos em favicon/.
Copy-Item (Join-Path $root 'favicon\favicon.ico') (Join-Path $root 'web\favicon.ico') -Force
Copy-Item (Join-Path $root 'favicon\favicon-32x32.png') (Join-Path $root 'web\favicon.png') -Force
Copy-Item (Join-Path $root 'favicon\apple-touch-icon.png') (Join-Path $root 'web\apple-touch-icon.png') -Force
Write-Output 'copiados: web\favicon.ico, web\favicon.png, web\apple-touch-icon.png'
Write-Output "Cor de fundo do ícone adaptativo: $backgroundColor (android\app\src\main\res\values\ic_launcher_background.xml)"
