param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [switch]$SkipK8s
)

$ErrorActionPreference = "Stop"

if (-not $SkipK8s) {
  $infra = Join-Path $RepoRoot "infra"
  Push-Location $infra
  try {
    $region = terraform output -raw region
    $cluster = terraform output -raw cluster_name
  } finally {
    Pop-Location
  }

  Write-Host "Eliminando namespace andes-prod (esto borra ALB y volumen EBS)..."
  aws eks update-kubeconfig --region $region --name $cluster 2>$null
  kubectl delete namespace andes-prod --ignore-not-found --timeout=300s
  Write-Host "Esperando 45s para que el controlador elimine el ALB..."
  Start-Sleep -Seconds 45
}

Push-Location (Join-Path $RepoRoot "infra")
try {
  Write-Host "Destruyendo infraestructura con Terraform..."
  terraform destroy -auto-approve
} finally {
  Pop-Location
}
