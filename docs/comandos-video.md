# Comandos para grabar la demo en vivo

> Abre **PowerShell** en `C:\Users\Mitchel\Downloads\Nueva carpeta\andes-market-ap7`.
> Antes de grabar ejecuta una sola vez (no lo muestres en cámara):

```powershell
. "C:\Users\Mitchel\AppData\Local\Temp\opencode\aws-env.ps1"
aws eks update-kubeconfig --region us-east-1 --name andes-eks-ormeno
$ALB = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
"http://$ALB"
```

**URL real para pegar en el navegador** (no escribas `http://$ALB` ahí, el navegador no entiende variables de PowerShell):

```
http://andes-alb-ormeno-930765903.us-east-1.elb.amazonaws.com
```

> **Nunca muestres** las variables `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` ni `AWS_SESSION_TOKEN`.

## 1. Nodos y addons (Fases 2 y 3)

```powershell
kubectl get nodes -o wide
kubectl get pods -n kube-system
kubectl top nodes
kubectl get storageclass
```

## 2. Aplicación y ALB (Fases 5 y 6)

```powershell
kubectl get all -n andes-prod
kubectl get ingress -n andes-prod
"http://$ALB"
```

Abre esa URL en el navegador, agrega un producto y luego:

```powershell
curl "http://$ALB/api/products"
curl "http://$ALB/api/version"
```

## 3. HPA con carga (Fase 7)

Terminal 1:

```powershell
kubectl get hpa -n andes-prod -w
```

Terminal 2:

```powershell
python load-test/load.py --url "http://$ALB/api/products" --duration 180 --workers 40
kubectl get pods -n andes-prod -l app=api
```

## 4. Pregunta 2: HPA sin requests (opcional, 90 s)

```powershell
.\scripts\demo-hpa-no-requests.ps1
```

Muestra `cpu: <unknown>/60%` y 2 réplicas fijas; al final restaura los requests solo.

## 5. Rolling update, versión rota y rollback (Fase 8)

```powershell
.\scripts\demo-rollout.ps1
```

Dura ~4 minutos y deja la evidencia en `docs/evidencias/fase8-rollout.txt`.
Si prefieres hacerlo a mano:

```powershell
$API = "730335284122.dkr.ecr.us-east-1.amazonaws.com/andes-api"
kubectl set image deployment/api api="$API`:v1.1.0" -n andes-prod
kubectl set env deployment/api APP_VERSION=v1.1.0 -n andes-prod
kubectl rollout status deployment/api -n andes-prod
kubectl get pods -n andes-prod -l app=api

# versión rota
$broken = (Get-Content k8s/demo/32-api-deployment-broken.yaml -Raw).Replace('__ECR_API__', $API)
Set-Content "$env:TEMP\broken.yaml" $broken
kubectl apply -f "$env:TEMP\broken.yaml"
kubectl get pods -n andes-prod -l app=api
kubectl rollout undo deployment/api -n andes-prod
kubectl rollout status deployment/api -n andes-prod
```

## 6. Logs en CloudWatch (Fase 9)

```powershell
aws logs describe-log-groups --log-group-name-prefix /andes --output table
aws logs filter-log-events --log-group-name /andes/eks/andes-prod --limit 5 --output text
```

## 7. Cierre y destrucción

Muestra `.github/workflows/deploy.yml`, el `README.md`, el PDF y luego:

```powershell
.\scripts\destroy.ps1
```

> La destrucción demora ~5 minutos. Si el video ya está completo, puedes destruir después de apagar la grabación.
