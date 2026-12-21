-- ДЗ 5. Приёмщик согласует с клиентом срок выдачи и стоимость работ.
-- Срок хранится в repair_orders, а состав и цены работ - в order_services.
-- Для проверки беру две открытые заявки без срока и работ из seed.sql.
-- Время указано по Владивостоку. Запускаю на свежей базе после schema.sql и seed.sql.
-- Сценарий А выполняю один раз, затем Б по шагам. Для повтора Б база уже готова.

-- А. Сохраняю срок и две работы по заявке №18 на Intel NUC.
-- До начала у №18 нет срока и ни одной работы.
SELECT r.id AS order_id, r.promised_at AT TIME ZONE 'Asia/Vladivostok' AS promised_local,
       s.service_type_id, s.quantity, s.unit_price
FROM repair_orders AS r
LEFT JOIN order_services AS s ON s.repair_order_id = r.id
WHERE r.id = 18
ORDER BY s.service_type_id;

BEGIN;

UPDATE repair_orders
SET promised_at = TIMESTAMPTZ '2026-11-25 18:00+10'
WHERE id = 18;

-- Диагностика и обновление BIOS.
INSERT INTO order_services (repair_order_id, service_type_id, quantity, unit_price)
VALUES (18, 1, 1, 700),
       (18, 19, 1, 1000);

COMMIT;

-- После COMMIT срок выдачи 25.11.2026 в 18:00.
-- Диагностика (№1) стоит 700 рублей, обновление BIOS (№19) ещё 1000. Всего 1700 рублей.
SELECT r.id AS order_id, r.promised_at AT TIME ZONE 'Asia/Vladivostok' AS promised_local,
       s.service_type_id, s.quantity, s.unit_price
FROM repair_orders AS r
LEFT JOIN order_services AS s ON s.repair_order_id = r.id
WHERE r.id = 18
ORDER BY s.service_type_id;

-- Б. По заявке №21 проверяю, что при ошибке не сохранится даже срок.
-- В одной вкладке Query Tool выполняю каждый шаг отдельно, без переподключения.

-- Б1. До начала у №21 срок NULL, работ нет.
SELECT r.id AS order_id, r.promised_at AT TIME ZONE 'Asia/Vladivostok' AS promised_local,
       s.service_type_id, s.quantity, s.unit_price
FROM repair_orders AS r
LEFT JOIN order_services AS s ON s.repair_order_id = r.id
WHERE r.id = 21
ORDER BY s.service_type_id;

-- Б2. Меняю срок и проверяю его до добавления работ.
BEGIN;

UPDATE repair_orders
SET promised_at = TIMESTAMPTZ '2026-12-02 17:00+10'
WHERE id = 21;

SELECT r.id AS order_id, r.promised_at AT TIME ZONE 'Asia/Vladivostok' AS promised_local,
       s.service_type_id, s.quantity, s.unit_price
FROM repair_orders AS r
LEFT JOIN order_services AS s ON s.repair_order_id = r.id
WHERE r.id = 21
ORDER BY s.service_type_id;
-- Сохранил строку до ошибки (поля идут в порядке SELECT)
-- 21 | 2026-12-02 17:00:00 | NULL | NULL | NULL

-- Б3. Выполняю только INSERT. В справочнике нет услуги с номером 999.
INSERT INTO order_services (repair_order_id, service_type_id, quantity, unit_price)
VALUES (21, 1, 1, 700),
       (21, 999, 1, 1500);

-- Сообщение PostgreSQL 18.7
-- ERROR:  23503: insert or update on table "order_services" violates foreign key constraint "order_services_service_fk"
-- DETAIL:  Key (service_type_id)=(999) is not present in table "service_types".

-- Б4. После ошибки отдельно выполняю откат в той же вкладке.
ROLLBACK;

-- Б5. Снова проверяю №21. Как и в начале, срок NULL, работ нет.
SELECT r.id AS order_id, r.promised_at AT TIME ZONE 'Asia/Vladivostok' AS promised_local,
       s.service_type_id, s.quantity, s.unit_price
FROM repair_orders AS r
LEFT JOIN order_services AS s ON s.repair_order_id = r.id
WHERE r.id = 21
ORDER BY s.service_type_id;
