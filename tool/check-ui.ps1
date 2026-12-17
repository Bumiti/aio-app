param(
  [string]$Flutter = 'flutter'
)

$ErrorActionPreference = 'Stop'
$flutterPath = (Get-Command -Name $Flutter -CommandType Application).Source
$dartPath = Join-Path (Split-Path -Parent $flutterPath) 'dart.bat'
if (-not (Test-Path -LiteralPath $dartPath)) {
  $dartPath = Join-Path (Split-Path -Parent $flutterPath) 'dart'
}
$root = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $root
try {
  & $flutterPath analyze --no-pub
  if ($LASTEXITCODE -ne 0) { throw 'Flutter analysis failed.' }
  & $flutterPath test --no-pub --dart-define=AIO_PREVIEW=true --reporter expanded
  if ($LASTEXITCODE -ne 0) { throw 'UI checks failed. Do not use the previous gallery.' }
  & $dartPath tool/ui_preview.dart
  if ($LASTEXITCODE -ne 0) { throw 'Could not package the gallery.' }
} finally {
  Pop-Location
}
