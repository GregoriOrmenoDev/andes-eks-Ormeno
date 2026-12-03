param(
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path
)

$ErrorActionPreference = "Stop"

$infra = Join-Path $RepoRoot "infra"
Push-Location $infra
try {
  $region = terraform output -raw region
  $cluster = terraform output -raw cluster_name
  $vpcId = terraform output -raw vpc_id
} finally {
  Pop-Location
}

Write-Host "Configurando kubectl para $cluster ($region)"
aws eks update-kubeconfig --region $region --name $cluster
if ($LASTEXITCODE -ne 0) { throw "update-kubeconfig failed" }

Write-Host "Esperando nodos Ready..."
kubectl wait --for=condition=Ready node --all --timeout=600s

helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ --force-update
helm repo add eks https://aws.github.io/eks-charts --force-update
helm repo update

Write-Host "Instalando metrics-server..."
helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system `
  --set "args[0]=--kubelet-insecure-tls" `
  --set "resources.requests.cpu=50m" `
  --set "resources.requests.memory=64Mi"

Write-Host "Instalando AWS Load Balancer Controller..."
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller -n kube-system `
  --set clusterName=$cluster `
  --set serviceAccount.create=true `
  --set serviceAccount.name=aws-load-balancer-controller `
  --set region=$region `
  --set vpcId=$vpcId `
  --set enableServiceMutatorWebhook=false

Write-Host "Esperando controlador EBS CSI (addon de EKS)..."
kubectl wait --for=condition=available deployment/ebs-csi-controller -n kube-system --timeout=300s

Write-Host "Pods de sistema:"
kubectl get pods -n kube-system
