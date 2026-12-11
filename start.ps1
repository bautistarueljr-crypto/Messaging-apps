param(
    [ValidateSet("user", "admin")]
    [string]$Mode = "user"
)

$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$backend = Join-Path $root "backend"
$frontend = Join-Path $root "frontend"
$venvPython = Join-Path $frontend ".venv\Scripts\python.exe"
$envFile = Join-Path $backend ".env"

if (-not (Test-Path -LiteralPath $envFile)) {
    throw "Backend configuration is missing: $envFile"
}

$dartCommand = Get-Command "dart" -ErrorAction SilentlyContinue
if (-not $dartCommand) {
    throw "Dart SDK was not found. Install Dart and ensure 'dart' is on PATH, then run this launcher again."
}
$dartExe = $dartCommand.Source

if (-not (Test-Path -LiteralPath $venvPython)) {
    $pythonExe = $null
    $uvPythonRoot = Join-Path $env:APPDATA "uv\python"
    if (Test-Path -LiteralPath $uvPythonRoot) {
        $candidate = Get-ChildItem -LiteralPath $uvPythonRoot -Directory |
            Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName "python.exe" } |
            Where-Object { Test-Path -LiteralPath $_ } |
            Select-Object -First 1
        if ($candidate) {
            $pythonExe = $candidate
        }
    }

    if (-not $pythonExe) {
        $pythonCommand = Get-Command "python.exe" -ErrorAction SilentlyContinue
        if ($pythonCommand) {
            $pythonExe = $pythonCommand.Source
        }
    }

    if (-not $pythonExe) {
        throw "Python was not found. Install Python, then run this launcher again."
    }

    Write-Host "Creating the frontend virtual environment..."
    & $pythonExe -m venv (Join-Path $frontend ".venv")
    if ($LASTEXITCODE -ne 0) {
        throw "Could not create the Python virtual environment."
    }
}

$requestsCheck = & $venvPython -c "import requests" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Installing frontend dependencies..."
    & $venvPython -m pip install -r (Join-Path $frontend "requirements.txt")
    if ($LASTEXITCODE -ne 0) {
        throw "Could not install frontend dependencies."
    }
}

Push-Location $backend
try {
    Write-Host "Checking Dart backend dependencies..."
    & $dartExe pub get
    if ($LASTEXITCODE -ne 0) {
        throw "Could not resolve Dart backend dependencies."
    }
}
finally {
    Pop-Location
}

$apiReady = $false
try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:8080/health" -TimeoutSec 2
    $apiReady = $health.status -eq "ok"
}
catch {
    $apiReady = $false
}

if (-not $apiReady) {
    $escapedBackend = $backend.Replace("'", "''")
    $escapedDart = $dartExe.Replace("'", "''")
    $backendCommand = "Set-Location -LiteralPath '$escapedBackend'; & '$escapedDart' run bin\server.dart"
    $encodedCommand = [Convert]::ToBase64String(
        [System.Text.Encoding]::Unicode.GetBytes($backendCommand)
    )
    $powershellExe = (Get-Process -Id $PID).Path
    Start-Process -FilePath $powershellExe -ArgumentList @(
        "-NoExit",
        "-EncodedCommand",
        $encodedCommand
    )

    Write-Host "Waiting for the backend API..."
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        Start-Sleep -Seconds 1
        try {
            $health = Invoke-RestMethod -Uri "http://127.0.0.1:8080/health" -TimeoutSec 2
            if ($health.status -eq "ok") {
                $apiReady = $true
                break
            }
        }
        catch {
            $apiReady = $false
        }
    }
}

if (-not $apiReady) {
    throw "The backend did not start. Check the backend PowerShell window for errors."
}

Start-Process -FilePath $venvPython `
    -ArgumentList @("main.py", $Mode) `
    -WorkingDirectory $frontend

Write-Host "Terminal Messenger ($Mode) is starting."
