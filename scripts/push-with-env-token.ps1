param(
    [string]$EnvFile,
    [string]$Target,
    [string]$HttpProxy,
    [string]$HttpsProxy,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$PushArgs
)

$ErrorActionPreference = "Stop"

function Show-Usage {
    @"
Usage: powershell -ExecutionPolicy Bypass -File scripts\push-with-env-token.ps1 [-EnvFile FILE] [-Target DIR] [-HttpProxy URL] [-HttpsProxy URL] [-- PUSH_ARGS...]

Runs git push with a temporary HTTPS credential helper that reads GITHUB_TOKEN
from an ignored .env file. It does not write tokens into remotes or Git config.

If PUSH_ARGS are omitted, defaults to: -u origin <current-branch>
"@ | Write-Host
}

function Die([string]$Message) {
    Write-Error "error: $Message"
    exit 1
}

function Resolve-DefaultEnvFile {
    $scriptDir = Split-Path -Parent $PSCommandPath
    $skillDir = Split-Path -Parent $scriptDir
    Join-Path $skillDir ".env"
}

function Load-EnvFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        Die "env file not found: $Path. Copy .env.sample to .env and fill GITHUB_TOKEN."
    }

    foreach ($rawLine in Get-Content -LiteralPath $Path -Encoding UTF8) {
        $line = $rawLine.Trim()
        if (-not $line -or $line.StartsWith("#") -or -not $line.Contains("=")) {
            continue
        }

        $parts = $line.Split("=", 2)
        $key = $parts[0].Trim()
        $value = $parts[1].Trim()

        if ($key -notmatch "^[A-Za-z_][A-Za-z0-9_]*$") {
            continue
        }

        if ($value.Length -ge 2) {
            if (($value.StartsWith('"') -and $value.EndsWith('"')) -or
                ($value.StartsWith("'") -and $value.EndsWith("'"))) {
                $value = $value.Substring(1, $value.Length - 2)
            }
        }

        [Environment]::SetEnvironmentVariable($key, $value, "Process")
    }
}

if ($PushArgs -contains "-h" -or $PushArgs -contains "--help") {
    Show-Usage
    exit 0
}

if (-not $EnvFile) {
    $EnvFile = Resolve-DefaultEnvFile
}
if (-not $Target) {
    $Target = (Get-Location).Path
}

Load-EnvFile $EnvFile

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Die "git is required"
}

$token = [Environment]::GetEnvironmentVariable("GITHUB_TOKEN", "Process")
if (-not $token) {
    Die "GITHUB_TOKEN is required in $EnvFile. Please fill it with a GitHub token that has permission to push this repo."
}

$pushUsername = [Environment]::GetEnvironmentVariable("GWM_PUSH_USERNAME", "Process")
if (-not $pushUsername) {
    $pushUsername = [Environment]::GetEnvironmentVariable("GWM_GITHUB_USERNAME", "Process")
}
if (-not $pushUsername -or $pushUsername -eq "your-github-user") {
    $pushUsername = "x-access-token"
}

if (-not $HttpProxy) {
    $HttpProxy = [Environment]::GetEnvironmentVariable("GWM_HTTP_PROXY", "Process")
}
if (-not $HttpsProxy) {
    $HttpsProxy = [Environment]::GetEnvironmentVariable("GWM_HTTPS_PROXY", "Process")
}

if (-not $PushArgs -or $PushArgs.Count -eq 0) {
    $currentBranch = (& git -C $Target branch --show-current).Trim()
    if (-not $currentBranch) {
        Die "cannot infer current branch; pass push args after --"
    }
    $PushArgs = @("-u", "origin", $currentBranch)
}

$env:GIT_TERMINAL_PROMPT = "0"
$env:GITHUB_TOKEN = $token
$env:GWM_PUSH_USERNAME = $pushUsername

$helper = '!f() { test "$1" = get || exit 0; echo username=$GWM_PUSH_USERNAME; echo password=$GITHUB_TOKEN; }; f'

$gitArgs = @(
    "-C", $Target,
    "-c", "credential.helper=",
    "-c", "credential.helper=$helper"
)

if ($HttpProxy) {
    $gitArgs += @("-c", "http.proxy=$HttpProxy")
}
if ($HttpsProxy) {
    $gitArgs += @("-c", "https.proxy=$HttpsProxy")
}

$gitArgs += @("push")
$gitArgs += $PushArgs

& git @gitArgs

exit $LASTEXITCODE
