param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [int]$Duration = 90,
  [int]$Workers = 80
)

$ErrorActionPreference = "Continue"
$outDir = Join-Path $RepoRoot "docs\evidencias"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$file = Join-Path $outDir "pregunta2-hpa-sin-requests.txt"

function Log {
  param([string]$Text)
  Write-Host $Text
  Add-Content -Path $file -Value $Text -Encoding utf8
}

"===== Pregunta 2: HPA sin requests.cpu =====" | Out-File -FilePath $file -Encoding utf8
"Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')" | Out-File -FilePath $file -Encoding utf8 -Append
"Namespace: andes-prod | Deployment: api | HPA: api (min=2, max=6, CPU=60%)" | Add-Content -Path $file -Encoding utf8
"" | Add-Content -Path $file -Encoding utf8

$alb = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
$url = "http://$alb/api/products"

Log "--- 1) Estado normal: con requests.cpu=100m ---"
Log ((kubectl get deployment api -n andes-prod -o jsonpath='{.spec.template.spec.containers[0].resources}' 2>&1 | Out-String))
Log ((kubectl get hpa api -n andes-prod 2>&1 | Out-String))
Start-Sleep -Seconds 5

Log "--- 2) Se eliminan requests.cpu y limits.cpu del contenedor (patch JSON) ---"
$removePatch = Join-Path $env:TEMP "hpa-remove-cpu.json"
$restorePatch = Join-Path $env:TEMP "hpa-restore-cpu.json"
Set-Content -Path $removePatch -Value '[{"op":"remove","path":"/spec/template/spec/containers/0/resources/requests/cpu"},{"op":"remove","path":"/spec/template/spec/containers/0/resources/limits/cpu"}]' -Encoding ascii
Set-Content -Path $restorePatch -Value '[{"op":"add","path":"/spec/template/spec/containers/0/resources/requests/cpu","value":"100m"},{"op":"add","path":"/spec/template/spec/containers/0/resources/limits/cpu","value":"500m"}]' -Encoding ascii
Log ((kubectl patch deployment api -n andes-prod --type=json --patch-file="$removePatch" 2>&1 | Out-String))
Log ((kubectl rollout status deployment/api -n andes-prod --timeout=240s 2>&1 | Out-String))
Log ((kubectl get deployment api -n andes-prod -o jsonpath='{.spec.template.spec.containers[0].resources}' 2>&1 | Out-String))

Log "--- 3) Se espera a que metrics-server y el HPA recalculen ---"
for ($i = 0; $i -lt 6; $i++) {
  Start-Sleep -Seconds 15
  Log ((kubectl get hpa api -n andes-prod 2>&1 | Out-String))
}

Log "--- 4) Carga de $Duration s con $Workers hilos contra la misma API ---"
$loadLog = Join-Path $outDir "pregunta2-load-result.txt"
$python = (Get-Command python).Source
$scriptPath = Join-Path $RepoRoot "load-test\load.py"
$argLine = "-u `"$scriptPath`" --url `"$url`" --duration $Duration --workers $Workers"
$proc = Start-Process -FilePath $python -ArgumentList $argLine -RedirectStandardOutput $loadLog -RedirectStandardError "$loadLog.err" -PassThru -NoNewWindow

$start = Get-Date
for ($i = 0; $i -lt 10; $i++) {
  Start-Sleep -Seconds 10
  $elapsed = [int]((Get-Date) - $start).TotalSeconds
  Log "===== t=${elapsed}s ====="
  Log ((kubectl get hpa api -n andes-prod 2>&1 | Out-String))
  Log ((kubectl get pods -n andes-prod -l app=api --no-headers 2>&1 | Out-String))
  if ($proc.HasExited -and $elapsed -gt 75) { break }
}
if (-not $proc.HasExited) { $proc.WaitForExit(120000) | Out-Null }
Log "--- Resultado del generador ---"
if (Test-Path $loadLog) { Log ((Get-Content $loadLog -Raw)) }
if (Test-Path "$loadLog.err") { Log ((Get-Content "$loadLog.err" -Raw)) }

Log "--- 5) Estado final sin requests.cpu ---"
Log ((kubectl get hpa api -n andes-prod 2>&1 | Out-String))
Log ((kubectl top pods -n andes-prod -l app=api 2>&1 | Out-String))

Log "--- 6) Se restaura requests.cpu=100m ---"
Log ((kubectl patch deployment api -n andes-prod --type=json --patch-file="$restorePatch" 2>&1 | Out-String))
Log ((kubectl rollout status deployment/api -n andes-prod --timeout=240s 2>&1 | Out-String))
Start-Sleep -Seconds 30
Log ((kubectl get hpa api -n andes-prod 2>&1 | Out-String))

Write-Host "Evidencia en $file"
