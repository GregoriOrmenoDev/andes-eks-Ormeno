param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

$ErrorActionPreference = "Continue"
$outDir = Join-Path $RepoRoot "docs\evidencias"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

function Save-Evidence {
  param(
    [string]$Name,
    [scriptblock]$Action
  )
  $file = Join-Path $outDir "$Name.txt"
  "===== $Name =====" | Out-File -FilePath $file -Encoding utf8
  "Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')" | Out-File -FilePath $file -Encoding utf8 -Append
  try {
    $result = & $Action 2>&1 | Out-String
    $result | Out-File -FilePath $file -Encoding utf8 -Append
    Write-Host "[ok] $Name"
  } catch {
    "ERROR: $($_.Exception.Message)" | Out-File -FilePath $file -Encoding utf8 -Append
    Write-Host "[err] $Name -> $($_.Exception.Message)"
  }
}

Save-Evidence "fase2-nodes" {
  kubectl get nodes -o wide
  kubectl get nodes --show-labels
  kubectl describe nodes | Select-String -Pattern "Name:|InternalIP|ExternalIP|Instance Type|Availability Zone|Ready"
}

Save-Evidence "fase3-addons" {
  kubectl get pods -n kube-system -o wide
  kubectl top nodes
  kubectl get storageclass
  kubectl get csidriver
  kubectl get deployment -n kube-system
}

Save-Evidence "fase4-ecr" {
  aws ecr describe-repositories --region us-east-1 --query "repositories[].repositoryName" --output table
  aws ecr describe-images --region us-east-1 --repository-name andes-api --query "sort_by(imageDetails,&imagePushedAt)[].{tag:imageTags[0],size:imageSizeInBytes,pushed:imagePushedAt}" --output table
  aws ecr describe-images --region us-east-1 --repository-name andes-frontend --query "sort_by(imageDetails,&imagePushedAt)[].{tag:imageTags[0],size:imageSizeInBytes,pushed:imagePushedAt}" --output table
}

Save-Evidence "fase5-app" {
  kubectl get all -n andes-prod -o wide
  kubectl get statefulset,pvc -n andes-prod
  kubectl get endpoints -n andes-prod
  kubectl describe statefulset db -n andes-prod
}

Save-Evidence "fase6-alb" {
  kubectl get ingress -n andes-prod
  kubectl describe ingress andes-ingress -n andes-prod
  $alb = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
  "ALB_DNS=$alb"
  if ($alb) {
    Start-Sleep -Seconds 20
    "GET http://$alb/ ->"
    (Invoke-WebRequest -UseBasicParsing "http://$alb/" -TimeoutSec 20).StatusCode
    "GET http://$alb/api/version ->"
    (Invoke-WebRequest -UseBasicParsing "http://$alb/api/version" -TimeoutSec 20).Content
    "POST http://$alb/api/products ->"
    (Invoke-WebRequest -UseBasicParsing -Method POST "http://$alb/api/products" -ContentType "application/json" -Body '{"name":"Laptop Andina","price":1999.90}' -TimeoutSec 20).Content
    "POST http://$alb/api/products (segundo) ->"
    (Invoke-WebRequest -UseBasicParsing -Method POST "http://$alb/api/products" -ContentType "application/json" -Body '{"name":"Cafe de Chanchamayo","price":34.50}' -TimeoutSec 20).Content
    "GET http://$alb/api/products ->"
    (Invoke-WebRequest -UseBasicParsing "http://$alb/api/products" -TimeoutSec 20).Content
  }
}

Save-Evidence "fase7-hpa" {
  kubectl get hpa -n andes-prod
  kubectl describe hpa api -n andes-prod
  kubectl top pods -n andes-prod
  kubectl get hpa -n andes-prod -o jsonpath='{.items[0].status.currentReplicas} / {.items[0].status.desiredReplicas}'
}

Save-Evidence "pregunta3-persistencia" {
  $before = kubectl exec -n andes-prod db-0 -- psql -U andes -d andes -t -c "SELECT count(*) FROM products;"
  "Productos antes: $before"
  kubectl delete pod db-0 -n andes-prod
  kubectl rollout status statefulset/db -n andes-prod --timeout=180s
  Start-Sleep -Seconds 5
  $after = kubectl exec -n andes-prod db-0 -- psql -U andes -d andes -t -c "SELECT count(*) FROM products;"
  "Productos despues: $after"
  kubectl get pvc -n andes-prod
}

Save-Evidence "fase9-destroy-pre" {
  kubectl get all -n andes-prod
  kubectl get ingress -n andes-prod
}

Write-Host "Evidencias guardadas en $outDir"
