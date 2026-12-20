"""
Locust-тест Rate Limiter.

Гейтвей: http://localhost:8080, эндпоинт /api/.
Канал задаётся заголовком Client-Type (web | mobile).

Ожидание: у [mobile] доля кода 429 выше, чем у [web]
(лимит 30 r/s жёстче, чем 50 r/s).

Запуск:
    locust -f rate_limiter.py --host=http://localhost:8080 --web-port=8082
Веб-интерфейс: http://localhost:8082
Рекомендуемые параметры: 50 пользователей, spawn rate 10.
"""
from locust import HttpUser, task, between


class WebUser(HttpUser):
    weight = 1
    wait_time = between(0.01, 0.05)

    @task
    def api_web(self):
        self.client.get(
            "/api/",
            headers={"Client-Type": "web"},
            name="/api/ [web]",
        )


class MobileUser(HttpUser):
    weight = 1
    wait_time = between(0.01, 0.05)

    @task
    def api_mobile(self):
        self.client.get(
            "/api/",
            headers={"Client-Type": "mobile"},
            name="/api/ [mobile]",
        )
