param([switch]$Rebuild, [switch]$NoBrowser)
$ErrorActionPreference = 'Stop'
$catalogProject = Split-Path -Parent $PSScriptRoot
$catalogRuntime = Join-Path $catalogProject '.report-work\runtime'
New-Item -ItemType Directory -Force -Path $catalogRuntime | Out-Null
Push-Location -LiteralPath $catalogProject
try {
    $nodeCommand = Get-Command node -ErrorAction Stop
    $catalogBundle = Join-Path $catalogProject 'build\web\main.dart.js'
    $catalogSources = Get-ChildItem -LiteralPath (Join-Path $catalogProject 'lib') -Recurse -File -Filter '*.dart'
    $catalogNeedsBuild = -not (Test-Path -LiteralPath $catalogBundle)
    if (-not $catalogNeedsBuild) {
        $catalogBuiltAt = (Get-Item -LiteralPath $catalogBundle).LastWriteTimeUtc
        $catalogNeedsBuild = @($catalogSources | Where-Object { $_.LastWriteTimeUtc -gt $catalogBuiltAt }).Count -gt 0
    }
    if ($Rebuild -or $catalogNeedsBuild) {
        & (Join-Path $PSScriptRoot 'build_web.ps1')
        if ($LASTEXITCODE -ne 0) { throw 'Flutter Web build failed. See the messages above.' }
    }
    function Test-CatalogApi {
        try { $catalogHealth = Invoke-RestMethod 'http://127.0.0.1:8090/api/__health' -TimeoutSec 2; return $catalogHealth.backend -eq 'PocketBase' -and $catalogHealth.features -contains 'accounts' }
        catch { return $false }
    }
    if (-not (Test-CatalogApi)) {
        if (Get-NetTCPConnection -LocalPort 8090 -State Listen -ErrorAction SilentlyContinue) { throw 'Port 8090 is occupied by another application.' }
        & $nodeCommand.Source (Join-Path $PSScriptRoot 'download_pocketbase.cjs')
        if ($LASTEXITCODE -ne 0) { throw 'Cannot prepare PocketBase executable.' }
        $catalogApi = Start-Process -FilePath $nodeCommand.Source -ArgumentList @('"' + (Join-Path $PSScriptRoot 'start_pocketbase.cjs') + '"') -WorkingDirectory $catalogProject -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $catalogRuntime 'pocketbase.log') -RedirectStandardError (Join-Path $catalogRuntime 'pocketbase-error.log')
        Set-Content -LiteralPath (Join-Path $catalogRuntime 'pocketbase.pid') -Value $catalogApi.Id
        for ($catalogAttempt = 0; $catalogAttempt -lt 40 -and -not (Test-CatalogApi); $catalogAttempt++) { Start-Sleep -Milliseconds 250 }
        if (-not (Test-CatalogApi)) { throw 'PocketBase did not start on 8090. Check .report-work/runtime/pocketbase-error.log.' }
    }
    $catalogWebReady = $false
    try { $catalogWebReady = (Invoke-WebRequest 'http://127.0.0.1:5555/manifest.json' -TimeoutSec 2 -UseBasicParsing).Content -match 'AutoCatalog' } catch {}
    if (-not $catalogWebReady) {
        $catalogWeb = Start-Process -FilePath $nodeCommand.Source -ArgumentList @('"' + (Join-Path $PSScriptRoot 'serve_web.js') + '"', '5555') -WorkingDirectory $catalogProject -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $catalogRuntime 'web.log') -RedirectStandardError (Join-Path $catalogRuntime 'web-error.log')
        Set-Content -LiteralPath (Join-Path $catalogRuntime 'web.pid') -Value $catalogWeb.Id
        for ($catalogAttempt = 0; $catalogAttempt -lt 20; $catalogAttempt++) {
            try { $catalogWebReady = (Invoke-WebRequest 'http://127.0.0.1:5555/manifest.json' -TimeoutSec 2 -UseBasicParsing).Content -match 'AutoCatalog' } catch {}
            if ($catalogWebReady) { break }
            Start-Sleep -Milliseconds 250
        }
        if (-not $catalogWebReady) { throw 'AutoCatalog web server did not start on 5555. Check .report-work/runtime/web-error.log.' }
    }
    Write-Host 'AutoCatalog ready: http://localhost:5555'
    Write-Host 'API health: http://localhost:8090/api/__health'
    if (-not $NoBrowser) { Start-Process 'http://localhost:5555' }
}
finally { Pop-Location }
