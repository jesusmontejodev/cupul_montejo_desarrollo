<#
PowerShell helper script to run Docker image tasks for the "Reporte Capítulo 5 - Imágenes en Docker".

Usage:
  1. Open Docker Desktop and ensure it's running.
  2. Open PowerShell as Administrator (or normal PowerShell if allowed).
  3. From the folder containing this script run:
       powershell -ExecutionPolicy Bypass -File .\docker_report_steps.ps1
     or
       Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass; .\docker_report_steps.ps1

This script will:
  - Check Docker availability
  - Save outputs of key commands to text files
  - Pull nginx, inspect history, save/load backup, and remove image
  - Launch an ubuntu container, run 'apt-get update', commit it to a new image
  - Tag the new image with your Docker Hub username (you will be prompted)

Note: docker push is NOT executed by default because it requires credentials.
      If you want to push, run `docker login` first and then `docker push <tag>`.
#>

function ExitWithMessage($msg, $code = 1) {
    Write-Host $msg -ForegroundColor Red
    exit $code
}

Write-Host "Starting Docker image tasks..." -ForegroundColor Cyan

# Check docker is available
try {
    docker version --format '{{.Server.Version}}' > $null 2>&1
} catch {
    ExitWithMessage "Docker does not appear to be available. Make sure Docker Desktop is running and you can run 'docker' from PowerShell." 2
}

# Prepare output folder
$outDir = Join-Path -Path (Get-Location) -ChildPath "docker_report_outputs"
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }

Write-Host "Output directory: $outDir" -ForegroundColor Green

Write-Host "1) Listing local images..." -ForegroundColor Yellow
docker images | Tee-Object -FilePath (Join-Path $outDir 'images_before.txt')

Write-Host "2) Searching Docker Hub for 'nginx'..." -ForegroundColor Yellow
docker search nginx | Tee-Object -FilePath (Join-Path $outDir 'search_nginx.txt')

Write-Host "3) Pulling official nginx image..." -ForegroundColor Yellow
docker pull nginx | Tee-Object -FilePath (Join-Path $outDir 'pull_nginx.txt')

Write-Host "4) Showing history for nginx..." -ForegroundColor Yellow
docker history nginx | Tee-Object -FilePath (Join-Path $outDir 'history_nginx.txt')

Write-Host "5) Saving nginx image to nginx_backup.tar..." -ForegroundColor Yellow
docker save -o (Join-Path $outDir 'nginx_backup.tar') nginx
Write-Host "Saved to: $(Join-Path $outDir 'nginx_backup.tar')" -ForegroundColor Green

Write-Host "6) Removing local nginx image (if present)..." -ForegroundColor Yellow
docker rmi -f nginx 2>&1 | Tee-Object -FilePath (Join-Path $outDir 'rmi_nginx.txt')

Write-Host "7) Loading nginx from backup file..." -ForegroundColor Yellow
docker load -i (Join-Path $outDir 'nginx_backup.tar') 2>&1 | Tee-Object -FilePath (Join-Path $outDir 'load_nginx.txt')

Write-Host "8) Creating an ubuntu container to modify and commit..." -ForegroundColor Yellow
# Run ubuntu detached; keep it sleeping so we can exec commands
docker run -d --name temp_ubuntu_for_commit ubuntu sleep infinity | Out-Null

Write-Host "Running 'apt-get update' inside the container (network needed)..." -ForegroundColor Yellow
docker exec temp_ubuntu_for_commit bash -lc "apt-get update -y" 2>&1 | Tee-Object -FilePath (Join-Path $outDir 'ubuntu_apt_update.txt')

Write-Host "Capturing container list..." -ForegroundColor Yellow
docker ps -a | Tee-Object -FilePath (Join-Path $outDir 'containers.txt')

$containerId = docker ps -a -q -f name=temp_ubuntu_for_commit
if (-not $containerId) { ExitWithMessage "Failed to find the ubuntu container." }

Write-Host "9) Committing the modified container to image 'mi_ubuntu_modificada'..." -ForegroundColor Yellow
docker commit $containerId mi_ubuntu_modificada 2>&1 | Tee-Object -FilePath (Join-Path $outDir 'commit_output.txt')

Write-Host "Listing images after commit..." -ForegroundColor Yellow
docker images | Tee-Object -FilePath (Join-Path $outDir 'images_after_commit.txt')

Write-Host "10) Tagging the new image for Docker Hub..." -ForegroundColor Yellow
$dockerUser = Read-Host "Enter your Docker Hub username (for tagging). Leave blank to skip tagging"
if ([string]::IsNullOrWhiteSpace($dockerUser)) {
    Write-Host "Skipping tagging because no username was provided." -ForegroundColor Yellow
} else {
    $tag = "$dockerUser/mi_ubuntu_modificada:v1"
    docker tag mi_ubuntu_modificada $tag 2>&1 | Tee-Object -FilePath (Join-Path $outDir 'tag_output.txt')
    Write-Host "Tagged as: $tag" -ForegroundColor Green
    docker images | Tee-Object -FilePath (Join-Path $outDir 'images_after_tag.txt')
    Write-Host "If you want to push this image to Docker Hub, first run: docker login" -ForegroundColor Cyan
    Write-Host "Then run: docker push $tag" -ForegroundColor Cyan
}

Write-Host "Cleaning up temporary container..." -ForegroundColor Yellow
docker stop temp_ubuntu_for_commit 2>$null | Out-Null
docker rm temp_ubuntu_for_commit 2>$null | Out-Null

Write-Host "All steps finished. Outputs and logs saved in: $outDir" -ForegroundColor Green
Write-Host "Files produced:" -ForegroundColor Cyan
Get-ChildItem -Path $outDir | ForEach-Object { Write-Host $_.Name }

Write-Host "Reminder: For your report, include terminal screenshots and the files in $outDir as evidence." -ForegroundColor Magenta
