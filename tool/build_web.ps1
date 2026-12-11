param(
    [string]$ApiBaseUrl = 'http://localhost:8090/api',
    [string]$BaseHref = '/',
    [switch]$Wasm,
    [string]$Output = '',
    [switch]$CopyOnly
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $Output) { $Output = Join-Path $env:SystemDrive 'flutter-builds\autocatalog' }
$catalogTarget = Join-Path $projectRoot 'build\web'
$apiUri = $null
if (-not [Uri]::TryCreate($ApiBaseUrl, [UriKind]::Absolute, [ref]$apiUri) -or $apiUri.Scheme -notin @('http','https') -or $apiUri.Query -or $apiUri.Fragment -or $apiUri.UserInfo) { throw 'API_BASE_URL must be an absolute HTTP(S) URL without credentials, query or fragment.' }
if (-not ($BaseHref.StartsWith('/') -and $BaseHref.EndsWith('/'))) { throw 'BaseHref must start and end with /' }
Push-Location -LiteralPath $projectRoot
try {
    if (-not $CopyOnly) {
        $buildArgs = @('build', 'web', '--release', '--no-web-resources-cdn', "--base-href=$BaseHref", "--dart-define=API_BASE_URL=$($ApiBaseUrl.TrimEnd('/'))", '--output', $Output)
        if ($Wasm) { $buildArgs += '--wasm' } else { $buildArgs += '--no-wasm-dry-run' }
        & flutter @buildArgs
        if ($LASTEXITCODE -ne 0) { throw 'Flutter build failed' }
    }
    Copy-Item -LiteralPath (Join-Path $Output 'index.html') -Destination (Join-Path $Output '404.html') -Force
    New-Item -ItemType File -Path (Join-Path $Output '.nojekyll') -Force | Out-Null
    New-Item -ItemType Directory -Path $catalogTarget -Force | Out-Null
    Copy-Item -Path (Join-Path $Output '*') -Destination $catalogTarget -Recurse -Force
    Copy-Item -LiteralPath (Join-Path $Output '.nojekyll') -Destination $catalogTarget -Force
    $sourceHash = (Get-FileHash -LiteralPath (Join-Path $Output 'main.dart.js')).Hash
    $targetHash = (Get-FileHash -LiteralPath (Join-Path $catalogTarget 'main.dart.js')).Hash
    if ($sourceHash -ne $targetHash) { throw 'Build copy verification failed' }
    Write-Host "Build ready: $catalogTarget; SHA256: $targetHash"
} finally { Pop-Location }
