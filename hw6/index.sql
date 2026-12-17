-- Запускаю на копии базы после импорта. В конце убираю тестовые строки и индекс.
BEGIN;

-- Проверяю, какие индексы уже есть у таблицы.
SELECT indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public' AND tablename = 'repair_orders';

-- Заявки из архива отменены через 30 минут. Все они старше ноября 2026 года.
-- Отрицательные номера нужны, чтобы не сдвинуть счётчик обычных заявок.
INSERT INTO repair_orders (id, device_id, employee_id, problem_description, received_at, cancelled_at)
SELECT -n, 1 + n % 24, 1 + n % 20, 'Архивная заявка ' || n,
       received, received + INTERVAL '30 minutes'
FROM (
    SELECT n, TIMESTAMPTZ '2020-01-01 09:00+10' + n * INTERVAL '1 hour' AS received
    FROM generate_series(1, 50000) AS g(n)
) AS archive;

ANALYZE repair_orders;
ANALYZE employees;

SELECT COUNT(*) AS total_orders FROM repair_orders;

-- Первый отчёт из reports.sql до создания индекса.
EXPLAIN ANALYZE
SELECT DATE_TRUNC('month', r.received_at AT TIME ZONE 'Asia/Vladivostok')::date AS month_start,
       e.full_name AS employee_name,
       COUNT(*) AS order_count
FROM repair_orders AS r
JOIN employees AS e ON e.id = r.employee_id
WHERE r.received_at >= TIMESTAMPTZ '2026-11-01 00:00+10'
  AND r.received_at <  TIMESTAMPTZ '2026-12-01 00:00+10'
GROUP BY month_start, e.id, e.full_name
HAVING COUNT(*) >= 3
ORDER BY month_start, order_count DESC, e.id;

CREATE INDEX repair_orders_received_at_idx ON repair_orders (received_at);

-- Тот же ноябрь и те же данные после создания индекса.
EXPLAIN ANALYZE
SELECT DATE_TRUNC('month', r.received_at AT TIME ZONE 'Asia/Vladivostok')::date AS month_start,
       e.full_name AS employee_name,
       COUNT(*) AS order_count
FROM repair_orders AS r
JOIN employees AS e ON e.id = r.employee_id
WHERE r.received_at >= TIMESTAMPTZ '2026-11-01 00:00+10'
  AND r.received_at <  TIMESTAMPTZ '2026-12-01 00:00+10'
GROUP BY month_start, e.id, e.full_name
HAVING COUNT(*) >= 3
ORDER BY month_start, order_count DESC, e.id;

ROLLBACK;
