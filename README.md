# Andes Market · AP7 Kubernetes y DevOps

Práctica calificada **S09 · AP7**: despliegue de una aplicación de 3 capas en **Amazon EKS** con infraestructura como código, ALB, HPA, rolling update, GitHub Actions y destrucción total.

- **Estudiante:** Gregori Mitchel Ormeño Sánchez
- **Curso:** Kubernetes y DevOps
- **Región:** `us-east-1`
- **Clúster:** `andes-eks-ormeno`
- **Repositorio:** https://github.com/GregoriOrmenoDev/andes-eks-Ormeno.git
- **Video:** https://youtu.be/Sj8x9NoZcyQ

## Arquitectura

```mermaid
flowchart LR
    U[Usuarios / Internet] --> ALB[ALB público - Ingress]

    subgraph VPC[VPC 10.0.0.0/16 - 2 AZ]
        subgraph PUB[Subredes públicas]
            ALB
            NAT[NAT Gateway]
        end

        subgraph PRIV[Subredes privadas]
            NG[EKS Managed Node Group<br/>2 x t3.small]
            FE[Frontend Nginx<br/>2 réplicas]
            API[API Node.js<br/>2-6 réplicas HPA]
            DB[(PostgreSQL<br/>StatefulSet + PVC 5Gi)]
            EBS[(EBS gp3)]
            NG --> FE
            NG --> API
            NG --> DB
            DB --- EBS
        end
    end

    GH[GitHub Actions] -->|OIDC / credenciales temporales| ECR[Amazon ECR]
    ECR --> NG
    MS[metrics-server] --> API
    LBC[AWS Load Balancer Controller] --> ALB
    CSI[EBS CSI Driver] --> EBS
```

## Resultados obtenidos

| Métrica | Resultado |
|---|---|
| Recursos Terraform | **22 creados** y **22 destruidos** (`terraform state list` vacío) |
| Nodos EKS | 2 × `t3.small` `Ready`, zonas `us-east-1a` y `us-east-1b`, sin IP pública |
| Prueba de carga | **50 078 solicitudes** en 3 min (~281 rps), 80 hilos |
| HPA | 2 → 4/5 réplicas al superar 60 % de CPU; volvió a 2 al terminar |
| Rolling update | `v1.0.0` → `v1.1.0` con **99,12 %** de disponibilidad (225/227) |
| Versión rota | `v1.2.0` con `FORCE_CRASH=true`: exit code 1, rollout sin completar, `v1.1.0` siguió activo |
| Rollback | `kubectl rollout undo` → `{"version":"v1.1.0"}` |
| Persistencia | `db-0` borrado y recreado; 3 productos conservados (PVC 5 Gi `gp3`) |
| Logs | CloudWatch `/andes/eks/andes-prod` con streams reales de API y frontend |
| Informe | `docs/informe.pdf` de **10 páginas** (límite 12) |

## Stack

| Capa | Tecnología |
|---|---|
| Frontend | Nginx no-root (`nginx-unprivileged`) + HTML/CSS/JS |
| API | Node.js 20 + Express + `pg` |
| Base de datos | PostgreSQL 16 en StatefulSet con PVC de 5 Gi |
| Infraestructura | Terraform 1.6+ (provider AWS 6.x) |
| Clúster | Amazon EKS 1.37 + node group administrado |
| Ingress | AWS Load Balancer Controller + ALB |
| Escalado | HPA `autoscaling/v2` (CPU 60 %, min 2, max 6) |
| Almacenamiento | EBS CSI Driver + StorageClass `gp3` |
| Métricas | metrics-server |
| CI/CD | GitHub Actions (build, push a ECR, deploy) |

## Estructura del repositorio

```text
andes-market-ap7/
├── apps/
│   ├── api/                 # API Node.js + Dockerfile multi-stage
│   └── frontend/            # Nginx estático + Dockerfile
├── infra/                   # Terraform: VPC, EKS, node group, ECR
├── k8s/                     # Namespace, ConfigMap, Secret de ejemplo,
│   ├── demo/                #   StatefulSet, Deployments, HPA, Ingress
│   └── ...
├── load-test/load.py        # Generador de carga para el HPA
├── scripts/                 # build-push, install-addons, deploy, destroy
├── .github/workflows/       # Pipeline de GitHub Actions
├── docs/                    # Informe y diagrama
└── README.md
```

## Requisitos

- AWS CLI v2, Terraform >= 1.6, kubectl, Helm, Docker y Git.
- Credenciales AWS con permisos para EKS, EC2, ECR y CloudFormation.
- `kubectl` configurado contra el clúster.

> **Nota sobre el laboratorio:** la cuenta usada es un laboratorio AWS Academy/Vocareum con EKS habilitado. Ese laboratorio **no permite crear roles IAM nuevos ni el proveedor OIDC**, por lo que no se pudo implementar IRSA clásico. Se usó el rol `LabRole` (con instance profile y permisos de CNI/EBS/ELB) para los nodos y los controladores. En una cuenta personal, el flujo recomendado es IRSA o EKS Pod Identity.

## Despliegue paso a paso

### 1. Infraestructura

```powershell
cd infra
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Esto crea:

- VPC `10.0.0.0/16` con 2 subredes públicas y 2 privadas en 2 AZ.
- Internet Gateway y **un solo NAT Gateway**.
- Clúster EKS 1.37 con endpoint público y privado.
- Node group administrado con 2 nodos `t3.small` (min 1, max 3) en subredes privadas.
- Addons: `vpc-cni`, `coredns`, `kube-proxy`, `aws-ebs-csi-driver`.
- Repositorios ECR `andes-api` y `andes-frontend`.

### 2. Imágenes en ECR

```powershell
./scripts/build-push.ps1 -Tag v1.0.0
```

### 3. Addons del clúster

```powershell
./scripts/install-addons.ps1
```

Instala `metrics-server` y `AWS Load Balancer Controller`. El driver EBS CSI viene como addon de EKS desde Terraform.

### 4. Aplicación

```powershell
./scripts/deploy.ps1 -ImageTag v1.0.0
```

Crea el namespace `andes-prod`, el Secret de la base de datos (contraseña aleatoria, no se sube a Git), PostgreSQL, la API, el frontend, el HPA y el Ingress ALB.

### 5. Verificación

```powershell
kubectl get nodes -o wide
kubectl get all -n andes-prod
kubectl get hpa -n andes-prod
kubectl get ingress -n andes-prod
kubectl top nodes
```

Prueba funcional:

```powershell
$ALB = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
curl "http://$ALB/api/version"
curl "http://$ALB/api/products"
curl -X POST "http://$ALB/api/products" -H "Content-Type: application/json" -d '{"name":"Laptop Andina","price":1999.90}'
curl "http://$ALB/api/products"
```

### 6. HPA

```powershell
# En otra terminal:
python load-test/load.py --url "http://$ALB/api/products" --duration 180 --workers 40

# Observar:
kubectl get hpa -n andes-prod -w
kubectl get pods -n andes-prod -w
```

### 7. Rolling update y rollback

```powershell
# Nueva versión
./scripts/build-push.ps1 -Tag v1.1.0
kubectl set image deployment/api api="<ECR_API>:v1.1.0" -n andes-prod
kubectl set env deployment/api APP_VERSION=v1.1.0 -n andes-prod
kubectl rollout status deployment/api -n andes-prod

# Versión rota
./scripts/build-push.ps1 -Tag v1.2.0
kubectl apply -f k8s/demo/32-api-deployment-broken.yaml
kubectl get pods -n andes-prod -w
kubectl logs -n andes-prod deployment/api --tail=30

# Rollback
kubectl rollout undo deployment/api -n andes-prod
kubectl rollout status deployment/api -n andes-prod
kubectl rollout history deployment/api -n andes-prod
```

### 8. Destrucción

```powershell
./scripts/destroy.ps1
```

Elimina el namespace (y con él el ALB y el volumen EBS) y luego ejecuta `terraform destroy`. Verifica en la consola que no queden EKS, NAT Gateway, ALB ni volúmenes EBS.

## Evidencias de las 9 fases

| Fase | Evidencia |
|---|---|
| 1. VPC y red | `terraform plan` / `terraform apply` + consola VPC |
| 2. Clúster EKS | `kubectl get nodes -o wide` |
| 3. Addons | `kubectl get pods -n kube-system` + `kubectl top nodes` |
| 4. Imágenes | `aws ecr describe-images --repository-name andes-api` |
| 5. App 3 capas | `kubectl get all -n andes-prod` + POST/GET de producto |
| 6. ALB | URL del ALB + `kubectl describe ingress -n andes-prod` |
| 7. HPA | `kubectl get hpa -w` durante la carga |
| 8. Rolling update | `kubectl rollout status` + pods fallando + `rollout undo` |
| 9. CI/CD y destroy | Workflow con OIDC listo; sin Secrets de AWS se ejecuta en verde y omite el deploy con un aviso. Logs CloudWatch y `terraform destroy` verificados |

Las capturas completas están en `docs/evidencias/*.png` y los resúmenes usados en el PDF en `docs/evidencias/resumen-*.png`. El informe final es **`docs/informe.pdf`** (10 páginas).

## Preguntas de comprensión

Las respuestas completas están en `docs/informe.md` (sección **Preguntas de comprensión**). Resumen:

1. Los nodos en subredes privadas no tienen IP pública; el NAT Gateway les da salida a Internet para descargar imágenes y actualizaciones. Si se elimina el NAT con el clúster activo, los nodos pierden esa salida y fallan los pulls de imágenes, las actualizaciones y el acceso a APIs externas.
2. Si se quitan los `requests` de CPU de la API, el HPA no puede calcular el porcentaje de utilización y queda en `<unknown>/60%`; por lo tanto, no escala aunque haya carga. Ojo: si solo se quita el request pero se deja el límite, Kubernetes usa el límite como request efectivo. Se demostró quitando ambos con 27 270 solicitudes y 2 réplicas fijas, y se restauraron los requests.
3. Al borrar el pod de PostgreSQL, el StatefulSet lo recrea y el PVC mantiene los datos. Lo evitan el StatefulSet, el PVC y el volumen EBS; borrar el PVC o el StatefulSet sí puede perder los datos.
4. `readinessProbe` decide si el pod recibe tráfico; `livenessProbe` decide si el contenedor se reinicia. Una readiness agresiva saca pods sanos del Service (503); una liveness mal configurada reinicia pods en bucle.
5. IRSA/Pod Identity usa OIDC para dar credenciales temporales y de mínimo privilegio a cada ServiceAccount, sin llaves fijas en el pod ni en Git. Las llaves fijas son de larga duración, difíciles de rotar y fáciles de filtrar. En este laboratorio no se pudo crear el proveedor OIDC ni roles IAM; se documenta la limitación.
6. Costo estimado 24/7: aproximadamente **USD 170–190/mes**. Dos cambios para reducirlo: usar nodos Spot/Graviton y apagar o destruir el clúster fuera del horario de clase; además, usar VPC endpoints para ECR/S3/CloudWatch y reducir el tráfico por NAT.

## Limitaciones conocidas

- **IRSA/OIDC:** el laboratorio Vocareum no permite `iam:CreateRole` ni `iam:CreateOpenIDConnectProvider`. El workflow de GitHub Actions está escrito para OIDC, pero en el laboratorio se ejecutó una validación local con credenciales temporales. En una cuenta personal basta con crear el proveedor OIDC y el rol `github-actions-andes` y guardar su ARN en el secret `AWS_ROLE_ARN`.
- **Pipeline:** el workflow incluye un fallback con secrets temporales (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`) para laboratorios sin OIDC. **No se suben llaves al repositorio**; solo se configuran como GitHub Secrets. Si no hay Secrets, un paso *Preflight* lo detecta y el workflow termina en verde omitiendo build/deploy con un aviso, en vez de fallar. Con `AWS_ROLE_ARN` (OIDC) o las tres llaves temporales configuradas, ejecuta build, push a ECR y deploy real.
- **Costo:** EKS y NAT Gateway generan costo por hora. El primer `terraform destroy` eliminó los **22 recursos** el **2026-12-03 a las 20:10 (-05:00)**; la verificación por tags no encontró EKS, NAT, ALB, EBS, ECR ni la VPC. Para grabar el video se recreó el ambiente y, al finalizar, se cerró la sesión de **AWS Academy/Vocareum (End Lab)**, que termina los recursos de la cuenta del laboratorio. En una cuenta personal, el paso final es `terraform destroy`.
- **Video:** https://youtu.be/Sj8x9NoZcyQ (5–8 minutos, demo completa).

## Créditos

Práctica desarrollada para el curso **Kubernetes y DevOps** (S09 · AP7), caso **Andes Market**.
