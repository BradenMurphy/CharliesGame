<#
Builds Charlie's Game for the web and publishes it to GitHub Pages.

  1. Asks the open Unity editor to do a web build (via CharliesGame/WebBuild.request, handled by CharlieWebBuild.cs)
  2. Waits for it to finish (~5-12 min) and checks it succeeded
  3. Copies the build from C:\GIT\CharlieGame\web into this repo's web\ folder
  4. Commits and pushes, which makes GitHub Actions redeploy the site

Usage (from this folder):
  powershell -ExecutionPolicy Bypass -File .\build-web.ps1             # build + copy + commit + push
  powershell -ExecutionPolicy Bypass -File .\build-web.ps1 -NoPush     # build + copy + commit, don't push
  powershell -ExecutionPolicy Bypass -File .\build-web.ps1 -SkipBuild  # just copy the latest build + commit + push
  Add -NoPause to skip the "Press Enter to close" at the end.

Unity must be open with the CharliesGame project.
#>
param(
    [switch]$SkipBuild,
    [switch]$NoPush,
    [switch]$NoPause,
    [int]$TimeoutMinutes = 30
)

$ErrorActionPreference = 'Stop'

$ProjectDir  = 'C:\GIT\CharlieGame\CharliesGame'
$BuildOut    = 'C:\GIT\CharlieGame\web'
$RequestPath = Join-Path $ProjectDir 'WebBuild.request'
$LogPath     = Join-Path $ProjectDir 'Snapshots\webbuild_log.txt'
$RepoDir     = $PSScriptRoot
$RepoWeb     = Join-Path $RepoDir 'web'
$GameUrl     = 'https://bradenmurphy.github.io/CharliesGame/'
$ActionsUrl  = 'https://github.com/BradenMurphy/CharliesGame/actions'

function Fail($msg) { throw $msg }

$ok = $false
try {
    # ---------- 1 + 2: build ----------
    if (-not $SkipBuild) {
        $unity = Get-Process Unity -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'CharliesGame*' }
        if (-not $unity) { Fail "Unity isn't open with the CharliesGame project. Open it in Unity Hub, then run this again." }

        if (Test-Path $RequestPath) {
            Write-Host "A web build request is already waiting - this run will wait for that build."
        } else {
            Set-Content -Path $RequestPath -Value "web build from build-web.ps1" -Encoding utf8
        }
        $started = Get-Date
        Write-Host "Web build requested at $($started.ToString('HH:mm:ss')). This usually takes 5-12 minutes..."

        $deadline = $started.AddMinutes($TimeoutMinutes)
        # wait for Unity to pick up the request
        while (Test-Path $RequestPath) {
            if ((Get-Date) -gt $deadline) { Fail "Unity never picked up the build request. Is the editor busy, in Play mode, or showing a dialog?" }
            Start-Sleep -Seconds 5
        }
        Write-Host "Unity has started building..."

        # wait for the log to end with DONE (the log is rewritten at the start of each build)
        $lastShown = 0
        while ($true) {
            if ((Get-Date) -gt $deadline) { Fail "Timed out after $TimeoutMinutes minutes. Check $LogPath" }
            Start-Sleep -Seconds 10
            if (-not (Test-Path $LogPath)) { continue }
            if ((Get-Item $LogPath).LastWriteTime -lt $started) { continue }
            $lines = @(Get-Content $LogPath)
            for ($i = $lastShown; $i -lt $lines.Count; $i++) { Write-Host "  $($lines[$i])" }
            $lastShown = $lines.Count
            if ($lines.Count -gt 0 -and $lines[-1] -match 'DONE') { break }
        }

        $log = Get-Content $LogPath -Raw
        if ($log -notmatch 'Result: Succeeded') { Fail "The web build did not succeed - see the log above." }
        Write-Host "Build succeeded." -ForegroundColor Green
    }

    # ---------- 3: copy into the repo ----------
    if (-not (Test-Path (Join-Path $BuildOut 'index.html'))) { Fail "No web build found in $BuildOut" }
    Write-Host "Copying $BuildOut -> $RepoWeb ..."
    robocopy $BuildOut $RepoWeb /E /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { Fail "Copy failed (robocopy exit code $LASTEXITCODE)." }

    # ---------- 4: commit + push ----------
    Push-Location $RepoDir
    try {
        git add web
        git diff --cached --quiet
        if ($LASTEXITCODE -eq 0) {
            Write-Host "The build is the same as what's already committed - nothing new to publish."
        } else {
            git commit -m "Web build $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
            if ($LASTEXITCODE -ne 0) { Fail "git commit failed." }

            if ($NoPush) {
                Write-Host "Committed. Not pushing (-NoPush). Run 'git push' when you're ready." -ForegroundColor Yellow
            } else {
                git push
                if ($LASTEXITCODE -ne 0) { Fail "git push failed." }
                Write-Host "Pushed! GitHub is redeploying - it'll be live in a few minutes." -ForegroundColor Green
                Write-Host "  Deploy progress: $ActionsUrl"
            }
        }
    }
    finally { Pop-Location }

    $ok = $true
}
catch {
    Write-Host ""
    Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red
}
finally {
    Write-Host ""
    Write-Host "Play the game here: $GameUrl" -ForegroundColor Cyan
    if (-not $NoPause) {
        Write-Host ""
        Read-Host "Press Enter to close"
    }
}

if (-not $ok) { exit 1 }
