# scaletestapp (local build)

Оригинальный образ ghcr.io/yandex-practicum/scaletestapp:latest недоступен анонимно
(403 denied), а клонирование/скачивание архива репозитория с GitHub блокируется.
Поэтому приложение собрано локально с идентичным поведением:

- GET / — отвечает "Hello, world!", увеличивает счётчик http_requests_total
  и выделяет 10 МБ памяти, которые никогда не освобождаются (утечка);
- GET /metrics — отдаёт метрики в формате Prometheus: http_requests_total;
- лимит утечки настраивается переменной окружения LEAK_MB (по умолчанию 10).

Базовые образы взяты с зеркала mirror.gcr.io, т.к. Docker Hub недоступен.
