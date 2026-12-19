# Task3. Динамическое масштабирование (HPA по памяти и по RPS)

## Что в наборе

| Файл | Назначение |
|---|---|
| `deployment.yaml` | Deployment тестового приложения (1 реплика, лимит памяти 30Mi) |
| `service.yaml` | Service (NodePort, порт 8080, nodePort 30080) |
| `hpa-memory.yaml` | HPA по памяти: 80% утилизации, max 10 реплик (часть 1) |
| `deployment-prometheus.yaml` | Версия Deployment с аннотациями скрейпа Prometheus (часть 2) |
| `hpa-rps.yaml` | HPA по custom-метрике RPS (часть 2) |
| `values-prometheus.yaml` | Helm-values для Prometheus (kube-prometheus-stack) со скрейпом подов по аннотациям |
| `values-prometheus-adapter.yaml` | Helm-values для Prometheus Adapter (правило rate → custom-метрика) |
| `locustfile.py` | Сценарий нагрузочного теста |
| `apply-all.sh` | Автоматический прогон обеих частей |

## Быстрый запуск

```bash
chmod +x apply-all.sh
./apply-all.sh
```

Скрипт делает всё по порядку и **дважды останавливается**: после части 1 и после части 2 —
в эти моменты вы запускаете нагрузку и снимаете скриншоты растущих реплик.
Скрипт печатает готовые команды для обоих вариантов запуска Locust (локально и в Docker).

## Требования

Есть два сценария окружения — выберите свой.

### Сценарий A: всё локально (minikube + pip)

- Docker Engine + minikube (драйвер docker по умолчанию),
- kubectl, helm,
- Python с пакетом `locust` (`pip install locust`).

### Сценарий B: с Docker (если Locust не установлен локально)

**1. Minikube с драйвером docker**

```bash
minikube start --driver=docker
```

- Если minikube внутри Docker Desktop (Windows/macOS): выделите Docker Desktop
  минимум **4 ГБ RAM и 2 CPU** (Settings → Resources), иначе кластер будет нестабилен
  — как раз та проблема, которую Task3 и лечит.
- Проверьте, что kubectl смотрит на minikube: `kubectl config current-context` → `minikube`.

**2. Locust в контейнере**

Сценарий нагрузки не требует установки Python — запускаем официальный образ:

```bash
docker run --rm -it \
  --network minikube \
  -p 8089:8089 \
  -v "$PWD":/mnt \
  locustio/locust -f /mnt/locustfile.py \
  --host http://$(minikube ip):30080
```

Разбор ключевых моментов:

- `--network minikube` — контейнер подключается к сети, где живёт узел minikube,
  поэтому видит его IP напрямую. Без этого контейнер на дефолтном bridge-мосту
  не достучится до адреса `192.168.49.x` (обе docker-сети изолированы друг от друга).
- `-p 8089:8089` — веб-интерфейс Locust открывается на хосте: `http://localhost:8089`.
- `-v "$PWD":/mnt` — в контейнер монтируется папка с `locustfile.py`.
- `--host http://$(minikube ip):30080` — NodePort сервиса. Порт 30080 закреплён
  в `service.yaml` именно затем, чтобы URL не менялся между запусками.

> На Windows используйте `%cd%` вместо `$PWD` (PowerShell: `${PWD}`).

Важно: если minikube запущен с другим драйвером (hyperkit, virtualbox) —
`minikube ip` всё равно вернёт IP узла, но флаг `--network minikube` не нужен,
и нагрузочный URL останется `http://<minikube ip>:30080`.

**3. Нагрузка**

В веб-интерфейсе `http://localhost:8089`: Number of users 30–100, Spawn rate 5,
Start swarming. Смотреть на рост реплик:

```bash
kubectl get hpa -w
kubectl get pods -w
minikube dashboard   # или скриншоты kubectl
```

## Часть 1: HPA по памяти (шаги)

```bash
kubectl apply -f deployment.yaml
kubectl apply -f service.yaml
kubectl apply -f hpa-memory.yaml
kubectl get hpa -w
```

- Пока metrics-server не накопит данные, HPA показывает `unknown` — это нормально,
  ждите 1–2 минуты.
- Requests памяти = 20Mi, а не 30Mi: метрика `Utilization` в HPA считается
  **от requests**. При requests = limits = 30Mi под убивался бы по OOM на пороге
  ~83%, раньше, чем HPA успевал бы масштабировать. При requests 20Mi порог 80%
  наступает на 16Mi, а до лимита остаётся запас — реплики успевают вырасти.

## Часть 2: HPA по RPS (шаги)

Цепочка метрики: `/metrics` приложения → Prometheus → Prometheus Adapter →
Custom Metrics API → HPA.

```bash
# HPA по памяти и HPA по RPS на одном Deployment сосуществовать не могут
kubectl delete hpa scaletestapp-hpa-memory || true

kubectl apply -f deployment-prometheus.yaml
kubectl rollout status deployment/scaletestapp

# Prometheus и Adapter
kubectl create namespace monitoring
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring -f values-prometheus.yaml
helm upgrade --install prometheus-adapter prometheus-community/prometheus-adapter \
  -n monitoring -f values-prometheus-adapter.yaml

kubectl apply -f hpa-rps.yaml
```

Проверка метрик в Prometheus (для скриншотов задания):

```bash
kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090
# → http://localhost:9090
# Targets: джоб kubernetes-pods должен быть UP (может занять 1-2 минуты).
# Graph: запрос http_requests_total должен возвращать серию.
```

Проверка custom-метрики через Adapter:

```bash
kubectl get --raw "/apis/custom.metrics.k8s.io/v1beta1/namespaces/default/pods/*/http_requests_per_second"
```

Порог в `hpa-rps.yaml`: `averageValue: "2"` (2 RPS на под). При 30 пользователях Locust
(интервал 1–5 с, в среднем ~3 с) суммарно ~10 RPS → HPA держит ~5 реплик;
при 100 пользователях доходит до максимума 10. Для более резкой реакции
снизьте `averageValue` до `"1"`.

## Что снять для сдачи

1. Часть 1: дашборд/логи с ростом реплик 1 → N под нагрузкой (до и во время теста).
2. Часть 2: скриншоты Prometheus Web UI (Targets с джобом `kubernetes-pods` UP,
   Graph с `http_requests_total`) и дашборд/логи с ростом реплик.

## Частые проблемы

| Симптом | Причина и решение |
|---|---|
| HPA `<unknown>` по памяти | metrics-server ещё не собрал данные (подождать) или включился с самоподписанными сертификатами: `minikube addons configure metrics-server`, перезапуск аддона |
| HPA по RPS: `unable to fetch metrics` в Events | Adapter ещё не поднялся или Prometheus не насобирал `http_requests_total` (подождать ~2 мин); проверить: `kubectl -n monitoring get pods` |
| Метрика в Adapter пустая | Приложение не отдает метрики (`kubectl exec` + curl /metrics) или джоб `kubernetes-pods` не видит аннотации — проверить Targets в Prometheus |
| Locust в Docker не достучался до приложения | Забыт `--network minikube` либо адрес не `http://$(minikube ip):30080` |
| `metrics-server` вообще не масштабирует | Проверьте `kubectl describe hpa`: в Events будет точная причина |
