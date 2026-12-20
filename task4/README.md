# Task4 — Rate Limiter и Circuit Breaker (NGINX)

Решение задания 4: разные лимиты запросов для веб- и мобильного каналов
(50 r/s и 30 r/s с одного IP) и паттерн Circuit Breaker для вызовов внешнего
логистического сервиса (таймаут 3s, отключение после 5 ошибок на 30s,
fallback-ответ).

## Состав

- `nginx_rate_limiter.conf` — Часть 1: Rate Limiter (50 r/s web, 30 r/s mobile)
- `nginx_circuit_breaker.conf` — Часть 2: Circuit Breaker для логистики
- `nginx_test_config.conf` — Часть 3: полный тестовый стенд (gateway 8080,
  мок бэкенда 8081, мок логистики 9090)
- `rate_limiter.py`, `circuit_breaker.py` — тесты Locust
- скриншоты срабатываний Rate Limiter и Circuit Breaker

## Как реализован Rate Limiter

В open-source nginx параметр `zone=` у директивы `limit_req` должен быть
статичным именем зоны — переменные там не поддерживаются (переменные
поддерживаются только в ключе зоны, а динамический `rate=` — только в
NGINX Plus). Поэтому выбор лимита сделан через маршрутизацию: единая точка
входа `/api/` по заголовку `Client-Type` переписывает запрос во внутренний
location `/web/` или `/mobile/`, каждый со своей зоной и кодом 429 при
превышении. Для клиента это по-прежнему один ресурс `/api/`.

## Как реализован Circuit Breaker

`upstream logistics_backend` с параметрами `max_fails=5 fail_timeout=30s`:
после 5 подряд неудачных попыток (ошибка соединения, таймаут 3s или код 5xx)
сервер отключается на 30 секунд. В это время nginx отдаёт контролируемый
fallback-ответ (503 с JSON) через `error_page -> @logistics_fallback`.
По истечении паузы nginx сам делает пробный запрос: успех — трафик
восстанавливается, ошибка — снова 30 секунд паузы.

## Запуск

```bash
sudo nginx -t -c "$(pwd)/nginx_test_config.conf"
sudo nginx -c "$(pwd)/nginx_test_config.conf"
```

Проверка руками:

```bash
curl -s -H "Client-Type: web" http://localhost:8080/api/
curl -s "http://localhost:8080/logistics/?type=fast"
```

Тесты Locust (запускать по очереди, веб-интерфейс откроется на
http://localhost:8082):

```bash
locust -f rate_limiter.py --host=http://localhost:8080 --web-port=8082
locust -f circuit_breaker.py --host=http://localhost:8080 --web-port=8082
```

Логи: `/tmp/nginx-task4-access.log`, `/tmp/nginx-task4-error.log`.
Остановка: `sudo nginx -s quit -c "$(pwd)/nginx_test_config.conf"`.

## Что ожидать в тестах

1. Rate Limiter: в Statistics Locust у `/api/ [mobile]` доля кода 429 выше,
   чем у `/api/ [web]` (лимит 30 r/s жёстче, чем 50 r/s). В error-логе —
   строки `limiting requests ... by zone "web_zone"/"mobile_zone"`.
2. Circuit Breaker: в логе Locust хронология — коды 500 (сервис сломался),
   затем серия 503 (fallback, контур разомкнут ~30 секунд), затем
   восстановление 200 на `type=fast`.

## Замечания

- Мок `type=slow` из задания отвечает мгновенно (директива `return` не умеет
  ждать), поэтому таймаут 3s в тесте не срабатывает на slow; контур
  гарантированно размыкается на `type=error`. Проверить сам таймаут можно,
  временно подменив upstream на недоступный адрес.
- В `nginx_circuit_breaker.conf` оставлен боевой hostname
  `logistics.company.com` из условия: для локального запуска используйте
  `nginx_test_config.conf`, где upstream заменён на тестовый сервер.
- Если `localhost:8082` не открывается из браузера Windows, используйте IP
  WSL (`hostname -I` в терминале WSL).
