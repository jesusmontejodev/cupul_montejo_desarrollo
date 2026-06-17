<#
Publish the current project to GitHub and configure GitHub Pages (docs/ folder).

What this script does:
- Verifies git is installed and Docker evidence files exist
- Creates a docs/ folder and copies report_evidence.html and docker_report_outputs into it
- Creates README.md and .nojekyll if missing
- Initializes a git repo (if none), commits files
- If GitHub CLI (gh) is available, offers to create the remote repo and push
- Otherwise asks for a remote URL to add and push

Notes:
- This script does not change your existing remote if one already exists unless you choose to overwrite it.
- After pushing, if you used gh to create the repo, the script will print the expected GitHub Pages URL.
- You may still need to enable Pages in repository Settings if needed (the script will try to open the web settings page when gh is available).

Usage (PowerShell):
  1. Open Docker Desktop and ensure it's running (not required for git operations).
  2. Open PowerShell in the project folder (where this script is located).
  3. Run: Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass; .\publish_github_pages.ps1
#>

function ExitWith($msg, $code=1) {
    Write-Host $msg -ForegroundColor Red
    exit $code
}

Write-Host "Publish to GitHub Pages helper" -ForegroundColor Cyan

# Check prerequisites
try { git --version > $null 2>&1 } catch { ExitWith "Git is required but not found in PATH. Install Git and retry." }

$root = Get-Location
$docs = Join-Path $root 'docs'
$evidenceDir = Join-Path $root 'docker_report_outputs'
$evidenceHtml = Join-Path $root 'report_evidence.html'

if (-not (Test-Path $evidenceHtml)) { ExitWith "Cannot find report_evidence.html in $root. Run the evidence script first." }
if (-not (Test-Path $evidenceDir)) { ExitWith "Cannot find docker_report_outputs in $root. Run the evidence script first." }

Write-Host "Creating docs/ and copying evidence files..." -ForegroundColor Yellow
if (-not (Test-Path $docs)) { New-Item -ItemType Directory -Path $docs | Out-Null }

Copy-Item -Path $evidenceHtml -Destination $docs -Force
Copy-Item -Path $evidenceDir -Destination $docs -Recurse -Force

# Create helpers
if (-not (Test-Path (Join-Path $root 'README.md'))) {
    "# Evidencias - Imágenes en Docker`n`nEste repositorio contiene las evidencias generadas para el Reporte Capítulo 5: Imágenes en Docker." | Out-File -FilePath (Join-Path $root 'README.md') -Encoding UTF8
}
if (-not (Test-Path (Join-Path $root '.nojekyll'))) { New-Item -ItemType File -Path (Join-Path $root '.nojekyll') | Out-Null }

# Initialize git repo if needed
$isGit = Test-Path (Join-Path $root '.git')
if (-not $isGit) {
    Write-Host "Initializing new git repository..." -ForegroundColor Yellow
    git init | Out-Null
} else {
    Write-Host "Git repository already initialized." -ForegroundColor Green
}

# Stage and commit
git add .
$commitMsg = "Add evidence and prepare GitHub Pages (docs/)"
try {
    git commit -m $commitMsg 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "No changes to commit or commit failed (maybe already committed)." -ForegroundColor Yellow
    } else {
        Write-Host "Committed changes." -ForegroundColor Green
    }
} catch {
    Write-Host "Commit step produced a message; continuing." -ForegroundColor Yellow
}

# Check for existing remote
$remote = git remote get-url origin 2>$null
if ($remote) {
    Write-Host "Existing remote 'origin' found: $remote" -ForegroundColor Green
    $useExisting = Read-Host "Use existing remote? (Y to use / any other key to add a new remote)"
    if ($useExisting -ne 'Y' -and $useExisting -ne 'y') { $remote = $null }
}

# GitHub CLI support
$ghAvailable = $false
try { gh --version > $null 2>&1; $ghAvailable = $true } catch { $ghAvailable = $false }

if (-not $remote) {
    if ($ghAvailable) {
        Write-Host "GitHub CLI detected. Will offer to create repo using gh." -ForegroundColor Cyan
        $repoName = Read-Host "Enter the GitHub repository name to create (e.g. evidencias-docker)"
        if ([string]::IsNullOrWhiteSpace($repoName)) { ExitWith "Repository name required to continue with gh." }
        $visibility = Read-Host "Visibility? (public/private) [public]"
        if ($visibility -ne 'private') { $visibility = 'public' }
        Write-Host "Creating repo $repoName ($visibility) and pushing..." -ForegroundColor Yellow
        gh repo create $repoName --$visibility --source=. --remote=origin --push
        if ($LASTEXITCODE -ne 0) { ExitWith "gh repo create failed. Check gh auth login and try again." }

        # Construct pages URL
        $user = (gh api user --jq .login) 2>$null
        if (-not $user) { $user = Read-Host "Could not determine GitHub username via gh. Enter your GitHub username to build the Pages URL (or leave blank to skip)" }
        if ($user) {
            $pagesUrl = "https://$user.github.io/$repoName/report_evidence.html"
            Write-Host "Expected Pages URL: $pagesUrl" -ForegroundColor Green
        }
        Write-Host "You can also open repository settings to verify Pages:"
        gh repo view --web
    } else {
        Write-Host "No GitHub CLI detected. You must provide a remote URL to push to GitHub." -ForegroundColor Cyan
        $remoteUrl = Read-Host "Enter the Git remote URL (https://github.com/USER/REPO.git)"
        if ([string]::IsNullOrWhiteSpace($remoteUrl)) { ExitWith "Remote URL required to push." }
        git remote add origin $remoteUrl 2>$null
        git push -u origin main
        if ($LASTEXITCODE -ne 0) { Write-Host "Push may have failed. Ensure the remote exists and you have permissions." -ForegroundColor Yellow }
        Write-Host "If you want GitHub Pages to serve from /docs, open the repo Settings -> Pages and select Branch: main, Folder: /docs." -ForegroundColor Cyan
    }
} else {
    Write-Host "Using existing remote 'origin'. Pushing branch 'main'..." -ForegroundColor Yellow
    git branch -M main
    git push -u origin main
    if ($LASTEXITCODE -ne 0) { Write-Host "Push failed or requires credentials. Check your auth." -ForegroundColor Red }
    Write-Host "If your Pages folder is /docs, enable it in the repository Settings -> Pages." -ForegroundColor Cyan
}

Write-Host "Done. Verify your site URL or open the repo in the browser to configure Pages if needed." -ForegroundColor Green
