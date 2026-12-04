param(
  [string]$ClusterName = "andes-eks-ormeno",
  [string]$Region = "us-east-1"
)

$ErrorActionPreference = "Stop"

Write-Host "Buscando instancias del cluster $ClusterName..."
$ids = aws ec2 describe-instances `
  --region $Region `
  --filters "Name=tag:eks:cluster-name,Values=$ClusterName" "Name=instance-state-name,Values=running" `
  --query "Reservations[].Instances[].InstanceId" `
  --output text

if (-not $ids) { throw "No se encontraron instancias para $ClusterName" }

foreach ($id in ($ids -split "\s+")) {
  Write-Host "IMDS hop limit 2 en $id"
  aws ec2 modify-instance-metadata-options `
    --region $Region `
    --instance-id $id `
    --http-endpoint enabled `
    --http-put-response-hop-limit 2 | Out-Null
}

# El controlador EBS CSI debe reiniciarse para tomar credenciales por IMDS con hop limit 2.
kubectl rollout restart deployment/ebs-csi-controller -n kube-system
kubectl rollout status deployment/ebs-csi-controller -n kube-system --timeout=300s
Write-Host "IMDS configurado en $($ids -split '\s+')."
