# serve.ps1 - serves this folder on http://localhost:5173
# Usage:  powershell -ExecutionPolicy Bypass -File web\serve.ps1
#         powershell -ExecutionPolicy Bypass -File web\serve.ps1 -Port 8080

param([int]$Port = 5173)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$portablePython = Join-Path (Split-Path -Parent $root) '_work\py\python.exe'

Write-Host ""
Write-Host "  GOGO Connect - SwiftUI preview" -ForegroundColor Cyan
Write-Host "  http://localhost:$Port" -ForegroundColor White
Write-Host "  (Ctrl+C to stop)" -ForegroundColor DarkGray
Write-Host ""

if (Test-Path $portablePython) {
    & $portablePython -m http.server $Port --directory $root
    return
}

$python = Get-Command py, python, python3 -ErrorAction SilentlyContinue | Select-Object -First 1
if ($python) {
    if ($python.Name -eq 'py.exe' -or $python.Name -eq 'py') {
        & $python.Source -3 -m http.server $Port --directory $root
    } else {
        & $python.Source -m http.server $Port --directory $root
    }
    return
}

Write-Host "No Python found. Install Python 3, or open web/index.html directly in a browser." -ForegroundColor Yellow
Write-Host "The page only needs a local HTTP server so that relative assets load identically to the app." -ForegroundColor DarkGray
