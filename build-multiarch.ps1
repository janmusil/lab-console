# =============================================================================
# build-multiarch.ps1 - Windows (PowerShell) equivalent of build-multiarch.sh
#
# Builds the web-app image for amd64 (Intel/AMD) AND arm64 and combines them
# into ONE multi-arch manifest, so the same image name runs on either platform.
#
#   .\build-multiarch.ps1                                   # local manifest localhost/lab-console:latest
#   .\build-multiarch.ps1 -Push registry.example.com/lab-console:latest
#   $env:PLATFORMS = "linux/amd64"; .\build-multiarch.ps1   # one chosen platform only
#
# Environment: IMAGE (default localhost/lab-console:latest)
#              PLATFORMS (default "linux/amd64 linux/arm64")
# Requires: podman (Podman Desktop / podman machine running).
# =============================================================================
param([string]$Push = "")

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$Image     = if ($env:IMAGE)     { $env:IMAGE }     else { "localhost/lab-console:latest" }
$Platforms = if ($env:PLATFORMS) { $env:PLATFORMS } else { "linux/amd64 linux/arm64" }

# Drop a previous image or manifest of the same name (errors are expected and ignored)
$ErrorActionPreference = "Continue"
podman manifest rm $Image *> $null
if ($LASTEXITCODE -ne 0) { podman rmi -f $Image *> $null }
$ErrorActionPreference = "Stop"

podman manifest create $Image | Out-Null
if ($LASTEXITCODE -ne 0) { throw "podman manifest create failed" }

foreach ($p in ($Platforms -split "\s+" | Where-Object { $_ })) {
    Write-Host ">> building $p"
    # --manifest adds each platform image to the manifest list
    podman build --platform $p --manifest $Image ./web-app
    if ($LASTEXITCODE -ne 0) { throw "podman build failed for $p" }
}

Write-Host ">> manifest ${Image}:"
podman manifest inspect $Image | Select-String '"architecture"|"os"'

if ($Push) {
    Write-Host ">> pushing manifest to $Push"
    podman manifest push --all $Image "docker://$Push"
    if ($LASTEXITCODE -ne 0) { throw "podman manifest push failed" }
}
