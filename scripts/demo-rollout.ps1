param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [string]$ApiRepo = ""
)

$ErrorActionPreference = "Continue"
$outDir = Join-Path $RepoRoot "docs\evidencias"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$file = Join-Path $outDir "fase8-rollout.txt"

function Log {
  param([string]$Text)
  Write-Host $Text
  Add-Content -Path $file -Value $Text -Encoding utf8
}

"===== Fase 8: rolling update, version rota y rollback =====" | Out-File -FilePath $file -Encoding utf8
"Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')" | Out-File -FilePath $file -Encoding utf8 -Append

$infra = Join-Path $RepoRoot "infra"
Push-Location $infra
try {
  if (-not $ApiRepo) { $ApiRepo = terraform output -raw ecr_api_repository_url }
} finally {
  Pop-Location
}

$alb = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
$publicUrl = "http://$alb/api/version"

Log "Repositorio: $ApiRepo"
Log "Estrategia: maxSurge=1, maxUnavailable=0, minReadySeconds=5"
Log ""

Log "--- 0) Punto de partida: v1.0.0 ---"
Log ((kubectl set image deployment/api api="$ApiRepo`:v1.0.0" -n andes-prod 2>&1 | Out-String))
Log ((kubectl set env deployment/api APP_VERSION=v1.0.0 -n andes-prod 2>&1 | Out-String))
Log ((kubectl rollout status deployment/api -n andes-prod --timeout=240s 2>&1 | Out-String))
Log ((kubectl get pods -n andes-prod -l app=api -o custom-columns="POD:.metadata.name,READY:.status.containerStatuses[0].ready,IMAGE:.spec.containers[0].image" 2>&1 | Out-String))
Log ("Version publica: " + (Invoke-WebRequest -UseBasicParsing $publicUrl -TimeoutSec 20).Content)

Log "--- 1) Rolling update a v1.1.0 con sonda de disponibilidad ---"
$probeOut = Join-Path $outDir "fase8-probe-result.txt"
$python = (Get-Command python).Source
$probeScript = Join-Path $RepoRoot "load-test\probe.py"
$probeArgs = "-u `"$probeScript`" --url `"$publicUrl`" --duration 100 --interval 0.2"
$probe = Start-Process -FilePath $python -ArgumentList $probeArgs -RedirectStandardOutput $probeOut -RedirectStandardError "$probeOut.err" -PassThru -NoNewWindow
Start-Sleep -Seconds 3

Log ((kubectl set image deployment/api api="$ApiRepo`:v1.1.0" -n andes-prod 2>&1 | Out-String))
Log ((kubectl set env deployment/api APP_VERSION=v1.1.0 -n andes-prod 2>&1 | Out-String))
Log ((kubectl rollout status deployment/api -n andes-prod --timeout=300s 2>&1 | Out-String))
Log ((kubectl get pods -n andes-prod -l app=api -o custom-columns="POD:.metadata.name,READY:.status.containerStatuses[0].ready,IMAGE:.spec.containers[0].image" 2>&1 | Out-String))
Log ("Version publica: " + (Invoke-WebRequest -UseBasicParsing $publicUrl -TimeoutSec 20).Content)

Log "--- Sonda de disponibilidad durante el rolling update ---"
$probe.WaitForExit(180000) | Out-Null
Log ((Get-Content $probeOut -Raw))
if (Test-Path "$probeOut.err") { Log ((Get-Content "$probeOut.err" -Raw)) }

Log "--- 2) Version rota v1.2.0 (FORCE_CRASH=true) ---"
$broken = (Get-Content (Join-Path $RepoRoot "k8s\demo\32-api-deployment-broken.yaml") -Raw).Replace("__ECR_API__", $ApiRepo)
$tmp = Join-Path $env:TEMP "andes-broken.yaml"
Set-Content -Path $tmp -Value $broken -Encoding utf8
Log ((kubectl apply -f $tmp 2>&1 | Out-String))
Start-Sleep -Seconds 45
Log ((kubectl get pods -n andes-prod -l app=api -o custom-columns="POD:.metadata.name,READY:.status.containerStatuses[0].ready,STATE:.status.containerStatuses[0].state.waiting.reason,RESTARTS:.status.containerStatuses[0].restartCount,IMAGE:.spec.containers[0].image" 2>&1 | Out-String))
Log ((kubectl get deployment api -n andes-prod 2>&1 | Out-String))
Log ((kubectl describe pods -n andes-prod -l app=api 2>&1 | Select-String -Pattern "State:|Reason:|Exit Code:|Restart Count:|Image:" | Out-String))
Log "--- Logs de la version rota ---"
Log ((kubectl logs -n andes-prod deployment/api --tail=20 2>&1 | Out-String))
Log ((kubectl rollout status deployment/api -n andes-prod --timeout=20s 2>&1 | Out-String))

Log "--- 3) Rollback con kubectl rollout undo ---"
Log ((kubectl rollout undo deployment/api -n andes-prod 2>&1 | Out-String))
Log ((kubectl rollout status deployment/api -n andes-prod --timeout=300s 2>&1 | Out-String))
Log ((kubectl get pods -n andes-prod -l app=api -o custom-columns="POD:.metadata.name,READY:.status.containerStatuses[0].ready,IMAGE:.spec.containers[0].image" 2>&1 | Out-String))
Log ((kubectl rollout history deployment/api -n andes-prod 2>&1 | Out-String))
Log ("Version publica tras rollback: " + (Invoke-WebRequest -UseBasicParsing $publicUrl -TimeoutSec 20).Content)

Write-Host "Evidencia de Fase 8 en $file"
