param(
  [string]$ImageTag = "v1.0.0",
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

$ErrorActionPreference = "Stop"

$infra = Join-Path $RepoRoot "infra"
Push-Location $infra
try {
  $region = terraform output -raw region
  $cluster = terraform output -raw cluster_name
  $apiRepo = terraform output -raw ecr_api_repository_url
  $frontendRepo = terraform output -raw ecr_frontend_repository_url
} finally {
  Pop-Location
}

Write-Host "Configurando kubectl para $cluster ($region)"
aws eks update-kubeconfig --region $region --name $cluster
if ($LASTEXITCODE -ne 0) { throw "update-kubeconfig failed" }

$rendered = Join-Path $RepoRoot "k8s\rendered"
if (Test-Path $rendered) { Remove-Item -Recurse -Force $rendered }
New-Item -ItemType Directory -Path $rendered | Out-Null

$files = @(
  "00-namespace.yaml",
  "01-configmap.yaml",
  "03-storageclass.yaml",
  "10-db-service.yaml",
  "11-db-statefulset.yaml",
  "20-api-service.yaml",
  "21-api-deployment.yaml",
  "22-api-hpa.yaml",
  "30-frontend-service.yaml",
  "31-frontend-deployment.yaml",
  "40-ingress.yaml"
)

foreach ($f in $files) {
  $content = Get-Content (Join-Path $RepoRoot "k8s\$f") -Raw
  $content = $content.Replace("__ECR_API__", $apiRepo)
  $content = $content.Replace("__ECR_FRONTEND__", $frontendRepo)
  $content = $content.Replace(":v1.0.0", ":$ImageTag")
  Set-Content -Path (Join-Path $rendered $f) -Value $content -NoNewline
}

Write-Host "Esperando nodos Ready..."
kubectl wait --for=condition=Ready node --all --timeout=600s

Write-Host "Esperando EBS CSI controller..."
kubectl wait --for=condition=available deployment/ebs-csi-controller -n kube-system --timeout=300s

kubectl apply -f (Join-Path $rendered "00-namespace.yaml")

# Password temporal generado en el momento; no se guarda en Git.
$password = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 24 | ForEach-Object { [char]$_ })
kubectl create secret generic andes-db-secret -n andes-prod `
  --from-literal=POSTGRES_PASSWORD=$password `
  --from-literal=PGPASSWORD=$password `
  --dry-run=client -o yaml | kubectl apply -f -
if ($LASTEXITCODE -ne 0) { throw "secret creation failed" }

kubectl apply -f (Join-Path $rendered "01-configmap.yaml")
kubectl apply -f (Join-Path $rendered "03-storageclass.yaml")
kubectl apply -f (Join-Path $rendered "10-db-service.yaml")
kubectl apply -f (Join-Path $rendered "11-db-statefulset.yaml")

Write-Host "Esperando PostgreSQL..."
kubectl rollout status statefulset/db -n andes-prod --timeout=300s

kubectl apply -f (Join-Path $rendered "20-api-service.yaml")
kubectl apply -f (Join-Path $rendered "21-api-deployment.yaml")
kubectl apply -f (Join-Path $rendered "22-api-hpa.yaml")
kubectl apply -f (Join-Path $rendered "30-frontend-service.yaml")
kubectl apply -f (Join-Path $rendered "31-frontend-deployment.yaml")

Write-Host "Esperando API y frontend..."
kubectl rollout status deployment/api -n andes-prod --timeout=300s
kubectl rollout status deployment/frontend -n andes-prod --timeout=300s

kubectl apply -f (Join-Path $rendered "40-ingress.yaml")

Write-Host "Recursos desplegados:"
kubectl get pods,svc,hpa,ingress -n andes-prod
