#!/usr/bin/env bash
# Развёртывание Task3 целиком: часть 1 (HPA по памяти) и часть 2 (HPA по RPS).
# Требуется: minikube, kubectl, helm. Нагрузка: locust (локально или в Docker — см. README).
set -euo pipefail

echo "=== 0. Minikube и metrics-server ==="
minikube start --driver=docker || minikube start
minikube addons enable metrics-server

echo "=== Часть 1: Deployment + Service + HPA по памяти ==="
kubectl apply -f deployment.yaml
kubectl apply -f service.yaml
kubectl apply -f hpa-memory.yaml
kubectl wait --for=condition=available deployment/scaletestapp --timeout=120s
kubectl get pods -l app=scaletestapp
kubectl get hpa

SERVICE_URL=$(minikube service scaletestapp --url)
MINIKUBE_IP=$(minikube ip)

echo
echo "================================================================"
echo ">>> ЧАСТЬ 1: запустите нагрузку и снимите скриншоты роста реплик."
echo ">>> minikube dashboard  (дашборд Kubernetes)"
echo ">>> kubectl get hpa -w  (реплики в реальном времени)"
echo
echo ">>> Вариант A — локальный locust (pip install locust):"
echo "    locust --host ${SERVICE_URL}"
echo
echo ">>> Вариант B — locust в Docker (см. README, раздел «Docker»):"
echo "    docker run --rm -it --network minikube -p 8089:8089 -v \"\$PWD\":/mnt \\"
echo "      locustio/locust -f /mnt/locustfile.py --host http://${MINIKUBE_IP}:30080"
echo
echo ">>> Веб-интерфейс Locust: http://localhost:8089 (30-100 пользователей)."
echo "================================================================"
read -r -p ">>> Нажмите Enter, когда скриншоты части 1 сняты..."

echo
echo "=== Часть 2: HPA по RPS через Prometheus + Adapter ==="
# Два HPA на один Deployment конфликтуют: заменяем HPA по памяти на HPA по RPS.
kubectl delete hpa scaletestapp-hpa-memory || true

kubectl apply -f deployment-prometheus.yaml
kubectl rollout status deployment/scaletestapp --timeout=180s

kubectl get namespace monitoring >/dev/null 2>&1 || kubectl create namespace monitoring
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring -f values-prometheus.yaml
kubectl -n monitoring wait --for=condition=available deployment/prometheus-kube-prometheus-operator \
  --timeout=300s || true
helm upgrade --install prometheus-adapter prometheus-community/prometheus-adapter \
  -n monitoring -f values-prometheus-adapter.yaml

echo
echo ">>> Prometheus поднимается 1-2 минуты. Проверка метрик:"
echo "    kubectl port-forward svc/prometheus-kube-prometheus-prometheus -n monitoring 9090:9090"
echo "    → http://localhost:9090, вкладка Targets: джоб kubernetes-pods должен быть UP."
echo ">>> Дождитесь статуса UP и нажмите Enter."
read -r -p ">>> Enter после проверки Targets..."

kubectl apply -f hpa-rps.yaml
kubectl get hpa

echo
echo "================================================================"
echo ">>> ЧАСТЬ 2: запустите нагрузку так же (вариант A или B выше)"
echo ">>> и снимите скриншоты роста реплик. Нагрузку нацеливайте на:"
echo "    http://${MINIKUBE_IP}:30080"
echo ">>> Тонкая настройка порога RPS: правьте averageValue в hpa-rps.yaml."
echo "================================================================"
