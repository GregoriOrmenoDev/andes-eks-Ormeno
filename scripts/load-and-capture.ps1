param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path,
  [int]$Duration = 180,
  [int]$Workers = 80
)

$ErrorActionPreference = "Continue"
$outDir = Join-Path $RepoRoot "docs\evidencias"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$file = Join-Path $outDir "fase7-hpa-load.txt"

function Log([string]$Text) {
  Write-Host $Text
  Add-Content -Path $file -Value $Text -Encoding utf8
}

"===== Fase 7: prueba de carga y HPA =====" | Out-File -FilePath $file -Encoding utf8
"Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')" | Out-File -FilePath $file -Encoding utf8 -Append

$alb = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
$url = "http://$alb/api/products"
Log "URL=$url"
Log "Duracion=${Duration}s Workers=$Workers"
Log ""
Log "--- Estado inicial ---"
Log (kubectl get hpa -n andes-prod 2>&1 | Out-String)
Log (kubectl get pods -n andes-prod -l app=api 2>&1 | Out-String)

Log "--- Iniciando generador de carga ---"
$loadLog = Join-Path $outDir "fase7-load-result.txt"
$python = (Get-Command python).Source
$scriptPath = Join-Path $RepoRoot "load-test\load.py"
$argLine = "-u `"$scriptPath`" --url `"$url`" --duration $Duration --workers $Workers"
$proc = Start-Process -FilePath $python -ArgumentList $argLine -RedirectStandardOutput $loadLog -RedirectStandardError "$loadLog.err" -PassThru -NoNewWindow

$start = Get-Date
for ($i = 0; $i -lt 22; $i++) {
  Start-Sleep -Seconds 10
  $elapsed = [int]((Get-Date) - $start).TotalSeconds
  Log ""
  Log "===== t=${elapsed}s ====="
  Log (kubectl get hpa -n andes-prod 2>&1 | Out-String)
  Log (kubectl get pods -n andes-prod -l app=api 2>&1 | Out-String)
  if ($proc.HasExited -and $elapsed -gt 120) { $i = 21 }
}

Log "--- Fin de la carga ---"
if (-not $proc.HasExited) { $proc.WaitForExit(60000) | Out-Null }
Log "Resultado del generador:"
if (Test-Path $loadLog) { Log (Get-Content $loadLog -Raw) }
if (Test-Path "$loadLog.err") { Log (Get-Content "$loadLog.err" -Raw) }

Log "--- Estado final ---"
Log (kubectl get hpa -n andes-prod 2>&1 | Out-String)
Log (kubectl top pods -n andes-prod 2>&1 | Out-String)

Write-Host "Evidencia en $file"
