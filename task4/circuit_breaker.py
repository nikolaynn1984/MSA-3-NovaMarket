"""
Task4, Part 2: тест Circuit Breaker для логистического сервиса.

Сценарий циклический (контур срабатывает многократно за прогон):
  - первые 12 секунд цикла: часть запросов идёт с type=error — логистика
    «ломается», после 5 неудач подряд nginx размыкает контур;
  - далее 40 секунд: обычный трафик type=fast — пока контур разомкнут,
    nginx отдаёт fallback (503), через fail_timeout=30s пробует upstream
    снова и получает успех — контур замыкается;
  - цикл повторяется, срабатывание и восстановление видны несколько раз.

Сообщения в терминал:
  🔌 Starting Circuit Breaker test...              — старт виртуального пользователя
  ⚡ Circuit Breaker activated under load          — контур разомкнут (fallback 503)
  ✔ Circuit restored: logistics service recovered  — контур замкнулся
"""

import time

from locust import HttpUser, task, between, events

PHASE_ERROR_SECONDS = 12   # длительность фазы «ломаем логистику»
CYCLE_SECONDS = 52         # полный цикл: 12 c ошибок + 40 c нормального трафика

# Состояние контура — только для вывода сообщений в терминал
cb_activated = False


def current_mode() -> str:
    """error, пока идёт фаза ошибок; иначе normal."""
    return "error" if time.monotonic() % CYCLE_SECONDS < PHASE_ERROR_SECONDS else "normal"


@events.request.add_listener
def track_circuit_state(**kwargs):
    """Печатаем срабатывание и восстановление контура один раз за цикл."""
    global cb_activated
    response = kwargs.get("response")
    status = response.status_code if response is not None else 0
    if status == 503 and not cb_activated:
        cb_activated = True
        print("\n⚡ Circuit Breaker activated under load\n")
    elif status == 200 and cb_activated:
        cb_activated = False
        print("\n✔ Circuit restored: logistics service recovered\n")


class CircuitBreakerUser(HttpUser):
    wait_time = between(0.2, 0.5)

    def on_start(self):
        print("🔌 Starting Circuit Breaker test...")

    @task
    def hit_logistics(self):
        if current_mode() == "error":
            self.client.get("/logistics/?type=error", name="[error]")
        else:
            self.client.get("/logistics/?type=fast", name="[fast]")
