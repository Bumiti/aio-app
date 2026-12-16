param(
  [string]$Flutter = 'flutter'
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $repo
try {
  $match = Select-String -LiteralPath 'pubspec.yaml' -Pattern '^version:\s*(\d+\.\d+\.\d+\+\d+)\s*$'
  if (@($match).Count -ne 1) {
    throw 'Expected one release version and build number in pubspec.yaml.'
  }
  $version = $match.Matches[0].Groups[1].Value
  & $Flutter build web --release --no-web-resources-cdn "--dart-define=TILY_BUILD_VERSION=$version"
  if ($LASTEXITCODE -ne 0) {
    throw "Flutter web build failed with exit code $LASTEXITCODE."
  }
} finally {
  Pop-Location
}
