$ErrorActionPreference = 'Stop'
& node (Join-Path $PSScriptRoot 'pr6_measure_builds.cjs')
if ($LASTEXITCODE -ne 0) { throw 'PR6 measurement builds failed; inspect docs/pr6/measurements' }
