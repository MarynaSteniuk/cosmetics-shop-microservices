# deploy/k8s — ручне розгортання (Лаб. 10, частини 2–3)

Власні маніфести для **gateway** і **catalog-api** (з багатоетапних Dockerfile) та мінімальна інфраструктура для catalog-api (SQL Server, Redis, RabbitMQ). Kubernetes — Docker Desktop (`kubectl config use-context docker-desktop`), namespace `default`.

| Файл | Що створює |
|---|---|
| `catalog-api-deployment.yaml` | Deployment catalog-api: 2 репліки, `catalog-api:v1`, `imagePullPolicy: IfNotPresent`, порт 8080, startup/liveness `/health/live`, readiness `/health/ready`, `envFrom` ConfigMap `catalog-config` + Secret `catalog-secrets` |
| `catalog-api-service.yaml` | ClusterIP Service `catalog-api`: port 80 → targetPort 8080, selector `app: catalog-api` |
| `gateway-deployment.yaml` | Deployment gateway: 2 репліки, `gateway:v1`, пробі `/health/live`, `/health/ready`, `envFrom` `gateway-config` + `gateway-secrets` |
| `gateway-service.yaml` | ClusterIP Service `gateway`: 80 → 8080 |
| `configmap.yaml` | `gateway-config` (адреси сервісів `services__<ім'я>__http__0` = DNS-імена Services, Jwt issuer/audience, `ASPNETCORE_ENVIRONMENT`) і `catalog-config` (Redis, seed) |
| `sql-*.yaml`, `redis-*.yaml`, `rabbitmq-*.yaml` | інфраструктура catalog-api: Deployment + ClusterIP Service (`sql:1433`, `redis:6379`, `rabbitmq:5672`) |
| `create-secrets.ps1` | створює Secrets командами `kubectl create secret` (значення не потрапляють у репозиторій) |
| `new-dev-token.ps1` | тестовий JWT, підписаний ключем із Secret `gateway-secrets` |

## 1. Образи з власних Dockerfile
З кореня репозиторію:
```
docker build -t catalog-api:v1 -f Services/Catalog/Catalog.Api/Dockerfile .
docker build -t gateway:v1 -f Platform.ApiGateway/Dockerfile .
```
Docker Desktop бачить локальні образи без реєстру, тому в Deployment `imagePullPolicy: IfNotPresent`.

## 2. Secrets (поза репозиторієм)
Secrets створюються лише командами kubectl; значень немає ні в YAML, ні в репозиторії. Те саме робить скрипт `create-secrets.ps1` (PowerShell), який без параметрів генерує випадкові паролі:
```powershell
$SQL_PASSWORD    = "<пароль SA: великі й малі літери, цифра, спецсимвол>"
$RABBIT_PASSWORD = "<пароль RabbitMQ: лише літери й цифри>"
$JWT_SECRET      = "<ключ підпису JWT з Лаб. 09, не менше 32 символів>"
$CATALOG_DB     = "Server=sql,1433;Database=CosmeticsCatalogEfDb;User ID=sa;Password=$SQL_PASSWORD;TrustServerCertificate=True;Encrypt=False"

kubectl create secret generic sql-secrets --from-literal=MSSQL_SA_PASSWORD="$SQL_PASSWORD"
kubectl create secret generic rabbitmq-secrets --from-literal=RABBITMQ_DEFAULT_USER=cosmetics --from-literal=RABBITMQ_DEFAULT_PASS="$RABBIT_PASSWORD"
kubectl create secret generic catalog-secrets `
  --from-literal=ConnectionStrings__CatalogDb="$CATALOG_DB" `
  --from-literal=ConnectionStrings__messaging="amqp://cosmetics:$RABBIT_PASSWORD@rabbitmq:5672" `
  --from-literal=Jwt__SecretKey="$JWT_SECRET"
kubectl create secret generic gateway-secrets --from-literal=Jwt__SecretKey="$JWT_SECRET"
```
Дані Secret лише закодовані в Base64, а не зашифровані: `kubectl get secret gateway-secrets -o yaml` показує значення, яке декодується з Base64. У production — шифрування etcd і зовнішні сховища (HashiCorp Vault, Azure Key Vault).

## 3. Застосування маніфестів
```
kubectl apply -f deploy/k8s/
kubectl get pods,services
kubectl describe pod -l app=catalog-api      # події, стан liveness/readiness
```
Або по файлах, як у методичці:
```
kubectl apply -f deploy/k8s/catalog-api-deployment.yaml -f deploy/k8s/catalog-api-service.yaml
kubectl apply -f deploy/k8s/gateway-deployment.yaml -f deploy/k8s/gateway-service.yaml
```

## 4. Запит через Gateway → catalog-api (DNS Kubernetes)
Gateway звертається до `http://catalog-api` (ConfigMap); вбудований DNS перетворює ім'я на адресу Service, IP не прописуються.
```powershell
kubectl port-forward service/gateway 8080:80      # окреме вікно; AppHost з Keycloak на 8080 має бути зупинений
$token = .\deploy\k8s\new-dev-token.ps1          # маршрути Gateway вимагають JWT (Лаб. 09)
curl.exe -i http://localhost:8080/api/products -H "Authorization: Bearer $token"
kubectl logs deploy/gateway | Select-String catalog
```

## 5. Контрольні точки
| Перевірка | Команда | Очікується |
|---|---|---|
| Відновлення пода | `kubectl delete pod <ім'я пода catalog-api>`, далі `kubectl get pods -l app=catalog-api` | Deployment одразу створює новий под (знову 2 з 2) |
| Readiness при недоступній базі | `kubectl scale deployment sql --replicas=0`, через ~30 с `kubectl get pods -l app=catalog-api` | поди catalog-api лишаються `Running`, але `READY 0/1` (виключені з Service), без перезапуску; повернути: `kubectl scale deployment sql --replicas=1` |
| Зміна ConfigMap | змінити значення в `configmap.yaml`, `kubectl apply -f deploy/k8s/configmap.yaml` | контейнер бачить нове значення лише після `kubectl rollout restart deploy/gateway` |
| Secret | `kubectl get secret gateway-secrets -o yaml` | значення в Base64 |

## 6. Видалення
```
kubectl delete -f deploy/k8s/
kubectl delete secret sql-secrets rabbitmq-secrets catalog-secrets gateway-secrets
```
