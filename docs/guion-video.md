# Guion del video · AP7 Andes Market (5 a 8 minutos)

> Graba la pantalla completa con OBS Studio, Xbox Game Bar (`Win+G`) o Loom.
> Ten abiertas: terminal PowerShell, consola AWS (EKS y VPC) y el navegador con el ALB.

## 0:00 – 0:30 · Presentación

- "Buenas tardes, soy Gregori Mitchel Ormeño Sánchez. Esta es la práctica S09-AP7 del curso Kubernetes y DevOps."
- Muestra el repositorio en GitHub: carpetas `infra`, `apps`, `k8s`, `.github/workflows`, `docs`.
- Aclara: región `us-east-1`, clúster `andes-eks-ormeno`, todo definido con Terraform.

## 0:30 – 1:30 · Fase 1 y 2: infraestructura y clúster

- Abre `infra/main.tf` y señala: VPC `10.0.0.0/16`, 2 subredes públicas, 2 privadas, 1 NAT Gateway.
- En la consola AWS → VPC: muestra las subredes y el NAT.
- Terminal:

```powershell
kubectl get nodes -o wide
```

- Señala: 2 nodos `Ready`, `t3.small`, IP privada, en 2 AZ distintas.
- En consola EKS: node group con min 1, max 3, desired 2.

## 1:30 – 2:15 · Fase 3 y 4: addons e imágenes

```powershell
kubectl get pods -n kube-system
kubectl top nodes
kubectl get storageclass
aws ecr describe-images --repository-name andes-api --region us-east-1 --output table
```

- Menciona: metrics-server, AWS Load Balancer Controller, EBS CSI, imágenes `v1.0.0` en ECR.

## 2:15 – 3:15 · Fase 5 y 6: aplicación de 3 capas y ALB

```powershell
kubectl get all -n andes-prod
kubectl get ingress -n andes-prod
```

- Abre el DNS del ALB en el navegador: se ve el frontend Nginx con el catálogo.
- Agrega un producto desde el formulario ("Laptop Andina", 1999.90).
- Muestra la respuesta:

```powershell
$ALB = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
curl "http://$ALB/api/products"
```

- Explica: `/` va al frontend y `/api` a la API; PostgreSQL guarda los productos.

## 3:15 – 5:00 · Fase 7: HPA con carga real

- Terminal 1:

```powershell
kubectl get hpa -n andes-prod -w
```

- Terminal 2:

```powershell
python load-test/load.py --url "http://$ALB/api/products" --duration 180 --workers 40
```

- Muestra cómo `TARGETS` sube por encima del 60 % y `REPLICAS` pasa de 2 a 4, 5 o 6.
- Al terminar la carga, muestra cómo baja después de la ventana de estabilización.
- Muestra la pregunta 2: quita los requests y `kubectl get hpa` queda en `<unknown>`; restáuralos.

## 5:00 – 6:20 · Fase 8: rolling update, versión rota y rollback

```powershell
kubectl set image deployment/api api="<ECR_API>:v1.1.0" -n andes-prod
kubectl rollout status deployment/api -n andes-prod
kubectl get pods -n andes-prod -l app=api
```

- Mientras corre, explica `maxSurge: 1` y `maxUnavailable: 0`: nunca hay menos pods disponibles.
- Aplica la versión rota `v1.2.0` con `FORCE_CRASH=true`.
- Muestra pods en `CrashLoopBackOff` y los logs.
- Diagnóstico: "la imagen nueva no pasa readiness porque el proceso sale con código 1".
- Rollback:

```powershell
kubectl rollout undo deployment/api -n andes-prod
kubectl rollout status deployment/api -n andes-prod
kubectl rollout history deployment/api -n andes-prod
```

## 6:20 – 7:10 · Fase 9: pipeline, CloudWatch y destrucción

- Muestra `.github/workflows/deploy.yml`: OIDC, build, push a ECR, deploy.
- Muestra los logs de la aplicación en CloudWatch (`/andes/eks/andes-prod`) o, si el laboratorio lo bloquea, `kubectl logs`.
- Muestra `scripts/destroy.ps1` y ejecuta la destrucción (o muestra el `terraform destroy` ya ejecutado y la consola sin clúster ni NAT).

## 7:10 – 8:00 · Cierre

- Responde brevemente: nodos privados + NAT, HPA necesita requests, PVC conserva datos, readiness vs liveness, IRSA/OIDC vs llaves fijas, costo ~USD 179/mes y cómo reducirlo.
- "La infraestructura quedó destruida. Gracias."

## Checklist antes de publicar

- [ ] Duración entre 5:00 y 8:00.
- [ ] Se ve el nombre y el repositorio.
- [ ] Se ve el ALB funcionando con un producto creado.
- [ ] Se ve el HPA escalando.
- [ ] Se ve el rollback recuperando el servicio.
- [ ] Se ve la destrucción o el `terraform destroy`.
- [ ] Subir a YouTube como "no listado" o a Drive con acceso por enlace.
- [ ] Pegar el enlace en `README.md` y en `docs/informe.md`.
