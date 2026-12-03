param(
  [string]$Tag = "v1.0.0",
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

$ErrorActionPreference = "Stop"

$infra = Join-Path $RepoRoot "infra"
Push-Location $infra
try {
  $region = terraform output -raw region
  $apiRepo = terraform output -raw ecr_api_repository_url
  $frontendRepo = terraform output -raw ecr_frontend_repository_url
} finally {
  Pop-Location
}

$registry = ($apiRepo -split '/')[0]
Write-Host "ECR registry: $registry"
aws ecr get-login-password --region $region | docker login --username AWS --password-stdin $registry
if ($LASTEXITCODE -ne 0) { throw "ECR login failed" }

Write-Host "Building API image ${apiRepo}:${Tag}"
docker build -t "${apiRepo}:${Tag}" (Join-Path $RepoRoot "apps/api")
if ($LASTEXITCODE -ne 0) { throw "API build failed" }
docker push "${apiRepo}:${Tag}"
if ($LASTEXITCODE -ne 0) { throw "API push failed" }

Write-Host "Building frontend image ${frontendRepo}:${Tag}"
docker build -t "${frontendRepo}:${Tag}" (Join-Path $RepoRoot "apps/frontend")
if ($LASTEXITCODE -ne 0) { throw "Frontend build failed" }
docker push "${frontendRepo}:${Tag}"
if ($LASTEXITCODE -ne 0) { throw "Frontend push failed" }

Write-Host "Imagenes publicadas:"
Write-Host "  ${apiRepo}:${Tag}"
Write-Host "  ${frontendRepo}:${Tag}"
