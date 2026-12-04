# Informe de la Práctica Calificada S09 · AP7

## Despliegue de infraestructura Kubernetes en AWS

**Curso:** Kubernetes y DevOps  
**Estudiante:** Gregori Mitchel Ormeño Sánchez  
**Docente:** Jean Carlos Simón Rojas  
**Región:** `us-east-1`  
**Clúster:** `andes-eks-ormeno`  
**Repositorio:** https://github.com/GregoriOrmenoDev/andes-eks-Ormeno.git  
**Video:** https://youtu.be/Sj8x9NoZcyQ

---

## 1. Resumen ejecutivo

Se desplegó una aplicación de tres capas para el caso **Andes Market** sobre **Amazon EKS 1.37**. La infraestructura se definió con **Terraform** (VPC, subredes, NAT, clúster, node group y repositorios ECR). La aplicación se publicó con **AWS Load Balancer Controller** mediante un Ingress `internet-facing`, se configuró **HPA** por CPU, se realizó un **rolling update** y un **rollback** ante una versión defectuosa, y se dejó un pipeline de **GitHub Actions** para construir y publicar imágenes en ECR. Al final se destruyó toda la infraestructura.

**Resultado:** aplicación disponible en el ALB, 2 réplicas iniciales de API y frontend, PostgreSQL con volumen EBS de 5 Gi, HPA de 2 a 6 réplicas y evidencias de las 9 fases.

---

## 2. Arquitectura

![Diagrama de arquitectura](diagrama.png)

*Figura 1. Diagrama propio de la arquitectura objetivo. El tráfico entra por el ALB público; los nodos, la aplicación y la base de datos permanecen en subredes privadas. El NAT Gateway permite la salida a Internet de los nodos.*

**Componentes:**

- **VPC `10.0.0.0/16`** con 2 zonas de disponibilidad.
- **2 subredes públicas** para el ALB y el NAT Gateway.
- **2 subredes privadas** para los nodos EKS, los pods y la base de datos.
- **1 Internet Gateway** y **1 NAT Gateway** (costo controlado).
- **EKS 1.37** con node group administrado de 2 nodos `t3.small` (mín. 1, máx. 3).
- **Addons:** `vpc-cni`, `coredns`, `kube-proxy` y `aws-ebs-csi-driver`.
- **AWS Load Balancer Controller** para crear el ALB del Ingress.
- **metrics-server** para el HPA.
- **ECR** con las imágenes `andes-api` y `andes-frontend`.
- **PostgreSQL 16** en StatefulSet con PVC `gp3` de 5 Gi.

---

## 3. Evidencias por fase

### Fase 1. Red: VPC, subredes, IGW, NAT y tags

**Comandos:**

```powershell
cd infra
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

**Evidencia:**

- `terraform plan`: 22 recursos a crear.
- VPC `10.0.0.0/16`, 2 subredes públicas, 2 privadas, IGW y 1 NAT Gateway.
- Tags `kubernetes.io/role/elb=1` en públicas y `kubernetes.io/role/internal-elb=1` en privadas.

![Fase 1 - Terraform apply](evidencias/resumen-fase1.png)

### Fase 2. Clúster EKS y node group

**Comando:**

```powershell
kubectl get nodes -o wide
```

**Evidencia:** 2 nodos `Ready` con IP privada, sin IP pública, en las subredes privadas.

![Fase 2 - Nodos EKS](evidencias/resumen-fase2.png)

### Fase 3. Addons: metrics-server, AWS Load Balancer Controller y EBS CSI

**Comandos:**

```powershell
kubectl get pods -n kube-system
kubectl top nodes
kubectl get storageclass
```

**Evidencia:** pods de `metrics-server`, `aws-load-balancer-controller` y `ebs-csi-controller` en `Running`; `kubectl top nodes` responde con métricas; StorageClass `gp3` creada.

![Fase 3 - Addons](evidencias/resumen-fase3.png)

### Fase 4. Imágenes Docker en ECR

**Comandos:**

```powershell
./scripts/build-push.ps1 -Tag v1.0.0
aws ecr describe-images --repository-name andes-api --region us-east-1
aws ecr describe-images --repository-name andes-frontend --region us-east-1
```

**Evidencia:** imágenes `v1.0.0` en ECR; Dockerfiles multi-stage y usuario no root.

![Fase 4 - ECR](evidencias/resumen-fase4.png)

### Fase 5. Aplicación de 3 capas en `andes-prod`

**Comandos:**

```powershell
kubectl get all -n andes-prod
$ALB = kubectl get ingress andes-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
curl "http://$ALB/api/products"
curl -X POST "http://$ALB/api/products" -H "Content-Type: application/json" -d '{"name":"Laptop Andina","price":1999.90}'
curl "http://$ALB/api/products"
```

**Evidencia:** PostgreSQL, API y frontend en `Running`; `POST` crea un producto y `GET` lo devuelve. La segunda captura es la interfaz real servida por el ALB con los productos persistidos en PostgreSQL.

![Fase 5 - Aplicación](evidencias/resumen-fase5.png)

![Fase 5 - Interfaz real por el ALB](evidencias/fase5-frontend.jpg)

### Fase 6. Ingress ALB

**Comandos:**

```powershell
kubectl describe ingress andes-ingress -n andes-prod
kubectl get ingress andes-ingress -n andes-prod
```

**Evidencia:** ALB `internet-facing`, rutas `/api` → API y `/` → frontend, DNS público del ALB.

![Fase 6 - ALB](evidencias/resumen-fase6.png)

### Fase 7. HPA con carga de 3 minutos

**Comandos:**

```powershell
python load-test/load.py --url "http://$ALB/api/products" --duration 180 --workers 40
kubectl get hpa -n andes-prod -w
kubectl get pods -n andes-prod -w
```

**Evidencia:** con 80 hilos durante 3 minutos se enviaron **50 078 solicitudes** (~281 rps). El HPA pasó de **2 a 4 y 5 réplicas** al superar el objetivo de CPU (113–151 % sobre 60 %); al terminar la carga volvió a 2 réplicas.

![Fase 7 - HPA bajo carga de 3 minutos](evidencias/resumen-fase7.png)

### Fase 8. Rolling update, versión rota y rollback

**Comandos:**

```powershell
./scripts/build-push.ps1 -Tag v1.1.0
kubectl set image deployment/api api="<ECR_API>:v1.1.0" -n andes-prod
kubectl set env deployment/api APP_VERSION=v1.1.0 -n andes-prod
kubectl rollout status deployment/api -n andes-prod

./scripts/build-push.ps1 -Tag v1.2.0
kubectl apply -f k8s/demo/32-api-deployment-broken.yaml
kubectl get pods -n andes-prod -w
kubectl logs -n andes-prod deployment/api --tail=30

kubectl rollout undo deployment/api -n andes-prod
kubectl rollout status deployment/api -n andes-prod
kubectl rollout history deployment/api -n andes-prod
```

**Evidencia:** actualización de `v1.0.0` a `v1.1.0` sin corte (sonda de disponibilidad: **99,12 %**, 225 de 227 solicitudes OK); la versión `v1.2.0` con `FORCE_CRASH=true` terminó con **exit code 1** y el rollout no completó, mientras la versión anterior siguió atendiendo; `kubectl rollout undo` recuperó `v1.1.0` y el endpoint público volvió a responder.

![Fase 8 - Rolling update](evidencias/resumen-fase8.png)

### Fase 9. GitHub Actions, CloudWatch y destrucción

**Pipeline:** `.github/workflows/deploy.yml` construye las imágenes, las publica en ECR y actualiza los deployments. Usa OIDC (`AWS_ROLE_ARN`) y, como fallback de laboratorio, credenciales temporales en GitHub Secrets.

**Logs:** un DaemonSet de **Fluent Bit** (`amazon-cloudwatch`) envía los logs de los contenedores a CloudWatch Logs. Se verificó el log group **`/andes/eks/andes-prod`** con streams reales de la API y del frontend.

![Fase 9 - Logs en CloudWatch](evidencias/resumen-fase9-logs.png)

**Destrucción:**

```powershell
./scripts/destroy.ps1
```

**Evidencia:** logs reales en CloudWatch (`/andes/eks/andes-prod`) y `terraform destroy` que eliminó **22 recursos**, con verificación por tags de que no quedan EKS, NAT, ALB, EBS, ECR ni la VPC `10.0.0.0/16`. El workflow se dejó listo en el repositorio; no se ejecutó en el laboratorio porque GitHub no puede asumir roles IAM/OIDC en esta cuenta (se documenta como limitación). Para la grabación del video se recreó el ambiente y, al finalizar, se cerró la sesión de AWS Academy/Vocareum (End Lab), que termina los recursos de esa cuenta de laboratorio.

![Fase 9 - Destrucción](evidencias/resumen-fase9-destroy.png)

---

## 4. Preguntas de comprensión

### 4.1. ¿Por qué los nodos van en subredes privadas y qué hace el NAT Gateway? ¿Qué falla si se elimina el NAT con el clúster activo?

Los nodos en subredes privadas no tienen dirección IP pública, por lo que no son accesibles directamente desde Internet. El **NAT Gateway** les permite iniciar conexiones salientes (descarga de imágenes desde ECR/Docker Hub, actualizaciones del sistema, telemetría, APIs de AWS) sin exponerlos. El ALB, que sí está en subredes públicas, recibe el tráfico de los usuarios y lo reenvía a los pods.

Si se elimina el NAT Gateway con el clúster activo, los nodos pierden la salida a Internet. Los pods que ya están corriendo pueden seguir respondiendo tráfico interno y el ALB puede seguir enviando requests, pero fallan:

- La descarga de imágenes nuevas (`ImagePullBackOff`).
- Las actualizaciones y el aprovisionamiento de nuevos nodos.
- El acceso a servicios externos y a APIs de AWS sin endpoint privado.
- Los nuevos pods que necesiten inicializar dependencias.

La arquitectura evita este punto único de falla usando un NAT por AZ en producción; en esta práctica se usó **un solo NAT** para reducir costo, como permite el enunciado.

### 4.2. Si se quitan los `requests` de CPU de la API, ¿el HPA sigue escalando? Demostrarlo.

No. El HPA de tipo `Resource` calcula el porcentaje de utilización como `uso_actual / request`. Si el contenedor no declara `requests.cpu`, el denominador no existe y el HPA no puede tomar una decisión de escalado.

**Demostración realizada (con carga real de ~290 rps):**

1. Con `requests.cpu: 100m`, el HPA mostró `cpu: 1%/60%` y escaló normalmente de 2 a 6 réplicas en la prueba de 3 minutos.
2. Se parcheó el deployment para eliminar `requests.cpu` **y** `limits.cpu`. Si solo se quita el request pero queda el límite, Kubernetes copia el límite como request efectivo y el HPA sigue calculando (con 500m de referencia); por eso se quitaron ambos.
3. `kubectl get hpa` mostró **`cpu: <unknown>/60%`** de forma sostenida.
4. Durante 90 segundos con 80 hilos (**27 270 solicitudes**) la CPU de los pods subió a 90m y 78m, pero el HPA **permaneció en 2 réplicas**: no pudo calcular el porcentaje.
5. Se restauró `requests.cpu: 100m` y `limits.cpu: 500m`; el HPA volvió a mostrar `cpu: 7%/60%`.

**Conclusión:** sin request no hay línea base contra la cual comparar el consumo, por lo que el HPA queda inutilizado aunque metrics-server entregue métricas. La solución es declarar siempre `resources.requests.cpu` (y `memory`).

![Pregunta 2 - HPA sin requests](evidencias/resumen-pregunta2.png)

### 4.3. Si se borra el pod de la base de datos, ¿se pierden los productos? ¿Qué objetos de Kubernetes lo evitan?

No se pierden. El pod de PostgreSQL es efímero, pero el **StatefulSet** lo recrea con el mismo nombre y el **PersistentVolumeClaim (PVC)** lo vuelve a montar sobre el mismo volumen EBS. Los datos viven en el volumen, no en el contenedor.

Los objetos que lo evitan son:

- **StatefulSet:** garantiza identidad estable y recrea el pod.
- **PersistentVolumeClaim:** solicita y conserva el volumen de 5 Gi.
- **StorageClass `gp3` + EBS CSI:** aprovisiona el volumen en la AZ del nodo.
- **`PGDATA`:** apunta al directorio montado, no al sistema de archivos efímero.

**Demostración:** se insertaron productos, se ejecutó `kubectl delete pod db-0 -n andes-prod`, el StatefulSet creó un nuevo `db-0`, y `GET /api/products` siguió devolviendo los mismos productos. Si se borra el PVC o el StatefulSet con `reclaimPolicy: Delete`, los datos sí se pierden.

![Pregunta 3 - Persistencia](evidencias/resumen-pregunta3.png)

### 4.4. Diferencia entre `readinessProbe` y `livenessProbe`. ¿Qué pasa si se configuran mal?

- **`readinessProbe`:** indica si el pod está listo para recibir tráfico. Si falla, Kubernetes lo saca de los endpoints del Service, pero **no lo reinicia**. Se usa para dependencias lentas (por ejemplo, la API esperando a PostgreSQL).
- **`livenessProbe`:** indica si el contenedor sigue vivo. Si falla repetidamente, Kubernetes **reinicia el contenedor**. Se usa para detectar bloqueos o procesos colgados.

Si se configuran mal:

- Una `readinessProbe` demasiado agresiva (timeout corto, pocos intentos) saca pods sanos del Service y los usuarios reciben **503**.
- Una `livenessProbe` demasiado agresiva reinicia pods en bucle (**CrashLoopBackOff**), generando indisponibilidad y pérdida de conexiones.
- Una `livenessProbe` que apunta a una ruta que depende de la base de datos puede reiniciar la API cuando la base está lenta, agravando el problema.

En esta práctica la API usa `/health` para ambas, con `initialDelaySeconds` y `failureThreshold` conservadores, y PostgreSQL usa `pg_isready`.

### 4.5. ¿Por qué usar IRSA/Pod Identity y OIDC en lugar de llaves AWS fijas?

Porque las llaves fijas (`AWS_ACCESS_KEY_ID` y `AWS_SECRET_ACCESS_KEY`) son credenciales de larga duración que suelen terminar en variables de entorno, imágenes o repositorios. Si se filtran, un atacante las usa hasta que se revoquen. Además, obligan a rotarlas manualmente y dificultan el mínimo privilegio.

**IRSA** (IAM Roles for Service Accounts) y **EKS Pod Identity** permiten que una `ServiceAccount` de Kubernetes asuma un rol IAM mediante **OIDC**, entregando credenciales temporales al pod. Ventajas:

- Credenciales de corta duración y rotación automática.
- Permisos específicos por ServiceAccount (mínimo privilegio).
- Sin llaves en el pod, en Git ni en variables de entorno.
- Auditoría clara en CloudTrail.

En este laboratorio AWS Academy no se pudo crear el proveedor OIDC ni roles IAM (`iam:CreateOpenIDConnectProvider` e `iam:CreateRole` denegados), por lo que se usó el rol de los nodos (`LabRole`) y se documentó la limitación. En una cuenta personal, el diseño correcto es IRSA o Pod Identity.

### 4.6. Costo mensual del ambiente 24/7 y dos cambios para reducirlo

**Estimación con precios de `us-east-1` (referencial):**

| Recurso | Cálculo | USD/mes |
|---|---|---:|
| EKS control plane | 0.10/h × 730 h | 73.00 |
| 2 nodos `t3.small` | 0.0208/h × 730 h × 2 | 30.37 |
| NAT Gateway | 0.045/h × 730 h + 100 GB × 0.045 | 37.35 |
| ALB | 0.0225/h × 730 h + LCU | 26.43 |
| EBS gp3 (25 GB) | 0.08/GB-mes × 25 GB | 2.00 |
| ECR (1 GB) | 0.10/GB-mes | 0.10 |
| CloudWatch Logs | uso moderado | 5.00 |
| Transferencia de datos | uso moderado | 5.00 |
| **Total aproximado** | | **179.25** |

El costo real puede variar por tráfico, logs y horas de uso. El enunciado estima ~USD 5/día con todo encendido, lo que equivale a ~USD 150/mes; nuestra estimación es del mismo orden.

**Dos cambios para reducirlo:**

1. **Usar nodos Spot o Graviton** (`t4g.small`) y escalar a cero fuera del horario de clase. Spot reduce el costo de cómputo hasta 70 %; Graviton tiene mejor relación precio/rendimiento.
2. **Reemplazar parte del tráfico del NAT por VPC Endpoints** para ECR, S3 y CloudWatch, y **destruir el clúster** cuando no se use. El NAT y el ALB son costos fijos por hora; apagar el ambiente fuera del horario elimina casi todo el gasto.

---

## 5. Problemas encontrados y soluciones

| Problema | Solución aplicada |
|---|---|
| Docker Desktop no estaba iniciado | Se inició Docker Desktop antes de construir las imágenes. |
| El laboratorio no permite `iam:CreateRole` ni `iam:CreateOpenIDConnectProvider` | Se usaron los roles EKS precreados y `LabRole` como rol de nodos; se documentó la limitación de IRSA. |
| El argumento `bootstrap_cluster_creator_admin_permissions` no existía a nivel de recurso en el provider AWS 6.x | Se movió dentro del bloque `access_config`. |
| El rol de nodos no tenía la política CNI adjunta | Se verificó que las políticas del laboratorio permiten las acciones de ENI/CNI; los nodos funcionaron. |
| El HPA no escalaba | Se confirmó que `metrics-server` estaba activo y que la API tenía `requests.cpu`; se demostró el caso sin requests. |
| La versión rota no fallaba | Se añadió `FORCE_CRASH=true` a la imagen `v1.2.0` para simular un fallo de arranque y se usó `rollout undo`. |
| El pipeline no puede usar OIDC en el laboratorio | Se dejó el workflow con OIDC y un fallback de credenciales temporales en GitHub Secrets; no se subieron llaves al repositorio. |

---

## 6. Conclusiones

- Terraform permitió crear una red y un clúster EKS reproducible, con separación de subredes públicas/privadas y un solo NAT para controlar costos.
- El ALB Controller y el Ingress integraron la aplicación de 3 capas con un endpoint público sin exponer los nodos.
- El HPA y el rolling update demostraron escalabilidad y despliegues sin corte; el rollback recuperó el servicio ante una versión defectuosa.
- La persistencia con StatefulSet + PVC + EBS protegió los datos ante la recreación del pod.
- La limitación de IAM/OIDC del laboratorio impidió implementar IRSA, pero el diseño y el pipeline quedaron preparados para una cuenta personal.
- Destruir la infraestructura al final es parte del ciclo de vida y evita costos innecesarios.

---

## Anexo A. Comandos de evidencia

```powershell
# Nodos y addons
kubectl get nodes -o wide
kubectl get pods -n kube-system
kubectl top nodes

# Aplicación
kubectl get all -n andes-prod
kubectl get ingress -n andes-prod

# HPA
kubectl get hpa -n andes-prod -w

# Rollback
kubectl rollout history deployment/api -n andes-prod
kubectl rollout undo deployment/api -n andes-prod

# Destrucción
./scripts/destroy.ps1
```

## Anexo B. Estructura del repositorio

```text
apps/api/          API Node.js + Dockerfile
apps/frontend/     Nginx estático + Dockerfile
infra/             Terraform (VPC, EKS, node group, ECR)
k8s/               Manifiestos de Kubernetes
k8s/demo/          Manifiesto de la versión rota v1.2.0
load-test/         Generador de carga
scripts/           build-push, install-addons, deploy, destroy
.github/workflows/ Pipeline de GitHub Actions
docs/              Informe, diagrama y evidencias
```
