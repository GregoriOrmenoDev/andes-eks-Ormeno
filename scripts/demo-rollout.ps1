param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [string]$ApiImage = ""
)

$ErrorActionPreference = "Continue"
$outDir = Join-Path $RepoRoot "docs\evidencias"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$file = Join-Path $outDir "fase8-rollout.txt"

function Log {
  param([string]$Text)
  $Text | Tee-Object -FilePath $file -Append
}

"===== Fase 8: rolling update, version rota y rollback =====" | Out-File -FilePath $file -Encoding utf8
"Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')" | Out-File -FilePath $file -Encoding utf8 -Append

$infra = Join-Path $RepoRoot "infra"
Push-Location $infra
try {
  $region = terraform output -raw region
  $apiRepo = terraform output -raw ecr_api_repository_url
} finally {
  Pop-Location
}
if (-not $ApiImage) { $ApiImage = $apiRepo }

Log "--- Estado inicial ---"
kubectl get deployment api -n andes-prod -o wide 2>&1 | Out-String | Log

Log "--- Rolling update a v1.1.0 (maxSurge=1, maxUnavailable=0) ---"
kubectl set image deployment/api api="$ApiImage`:v1.1.0" -n andes-prod 2>&1 | Out-String | Log
kubectl set env deployment/api APP_VERSION=v1.1.0 -n andes-prod 2>&1 | Out-String | Log
kubectl rollout status deployment/api -n andes-prod --timeout=300s 2>&1 | Out-String | Log
kubectl get pods -n andes-prod -l app=api -o wide 2>&1 | Out-String | Log
kubectl rollout history deployment/api -n andes-prod 2>&1 | Out-String | Log

Log "--- Version rota v1.2.0 (FORCE_CRASH=true) ---"
$broken = (Get-Content (Join-Path $RepoRoot "k8s\demo\32-api-deployment-broken.yaml") -Raw).Replace("__ECR_API__", $apiRepo)
$tmp = Join-Path $env:TEMP "andes-broken.yaml"
Set-Content -Path $tmp -Value $broken -Encoding utf8
kubectl apply -f $tmp 2>&1 | Out-String | Log
Start-Sleep -Seconds 45
kubectl get pods -n andes-prod -l app=api -o wide 2>&1 | Out-String | Log
kubectl get deployment api -n andes-prod 2>&1 | Out-String | Log
kubectl describe pods -n andes-prod -l app=api 2>&1 | Select-String -Pattern "State:|Reason:|Exit Code:|Restart Count:|Image:" | Out-String | Log
kubectl logs -n andes-prod deployment/api --tail=25 2>&1 | Out-String | Log
kubectl rollout status deployment/api -n andes-prod --timeout=15s 2>&1 | Out-String | Log

Log "--- Rollback ---"
kubectl rollout undo deployment/api -n andes-prod 2>&1 | Out-String | Log
kubectl rollout status deployment/api -n andes-prod --timeout=300s 2>&1 | Out-String | Log
kubectl get pods -n andes-prod -l app=api -o wide 2>&1 | Out-String | Log
kubectl rollout history deployment/api -n andes-prod 2>&1 | Out-String | Log

$alb = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>$null
if ($alb) {
  Log "--- Verificacion funcional post-rollback: http://$alb/api/version ---"
  try {
    (Invoke-WebRequest -UseBasicParsing "http://$alb/api/version" -TimeoutSec 20).Content | Out-String | Log
  } catch {
    "ERROR: $($_.Exception.Message)" | Out-String | Log
  }
}

Write-Host "Evidencia de Fase 8 en $file"
