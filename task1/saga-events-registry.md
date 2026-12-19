# Task 1 — Реестр событий Saga-хореографии оформления заказа

## Сценарий: оформление заказа покупателем

| Этап | Тип события | Название |
|---|---|---|
| Покупатель подтвердил состав заказа | domain | `OrderCreated` |
| Товары успешно зарезервированы на складе | domain | `StockReserved` |
| Резервирование не удалось (товара нет в нужном количестве) | failure | `StockReservationFailed` |
| Платёж успешно проведён | domain | `PaymentSucceeded` |
| Ошибка оплаты (отказ шлюза, недостаточно средств) | failure | `PaymentFailed` |
| Возврат средств покупателю выполнен | compensation | `RefundSucceeded` |
| Заявка на доставку принята логистическим провайдером | domain | `DeliveryConfirmed` |
| Заявка на доставку не создана (отказ провайдера / ошибка интеграции) | failure | `DeliveryRequestFailed` |
| Заявка на доставку отменена | compensation | `DeliveryCancelled` |
| Резерв на складе снят (компенсация) | compensation | `StockReleased` |
| Заказ отменён | failure | `OrderCancelled` |
| Продавец уведомлён о новом заказе | domain | `SellerNotified` |
| Покупатель уведомлён об изменении статуса заказа | domain | `CustomerNotified` |

## Поток Saga (хореография)

1. `Order Service` публикует `OrderCreated`.
2. `Inventory Service` резервирует товары:
   - успех → `StockReserved`;
   - нехватка товара → `StockReservationFailed` → `Order Service` отменяет заказ (`OrderCancelled`).
3. `Payment Service` по `StockReserved` создаёт платёж в шлюзе:
   - успех → `PaymentSucceeded`;
   - отказ → `PaymentFailed` → компенсация: `Inventory Service` снимает резерв (`StockReleased`), `Order Service` отменяет заказ.
4. `Delivery Service` по `PaymentSucceeded` создаёт заявку на доставку:
   - успех → `DeliveryConfirmed`;
   - отказ → `DeliveryRequestFailed` → компенсации: возврат средств (`RefundSucceeded` у `Payment Service`) и снятие резерва (`StockReleased`), затем `OrderCancelled`.
5. `Notification Service` подписан на доменные события и рассылает уведомления продавцу и покупателю (`SellerNotified`, `CustomerNotified`).

## Инварианты

- Все потребители событий идемпотентны (повторная доставка не ломает состояние).
- Каждый сервис, публикующий событие в БД + событие, использует паттерн **transactional outbox**.
- Компенсации срабатывают только для уже выполненных шагов (последовательность компенсаций обратна последовательности шагов).
