-- ДЗ 4. Время в отчётах указано по Владивостоку.

-- 1. Кто принял хотя бы три заявки за ноябрь 2026 года?
-- У Марии Комаровой 4 заявки (№2, 3, 4, 23), у Никиты Рябова 3 (№5, 6, 7).
-- №2 от 1 ноября в 00:00 входит в расчёт, №24 от 1 декабря в 00:00 уже нет.
-- У Веры Литвиновой только 2 заявки, поэтому HAVING её исключает.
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

-- 2. Какие заявки просрочены к концу 22 ноября и у кого задержка выше средней?
-- По №9 срок был 12 ноября в 18:00. До полуночи 23 ноября прошло 10 дней и 6 часов.
-- По №17 срок был 22 ноября в 18:00, а ноутбук выдали 23 ноября в 11:00.
-- На конец дня у №17 было 6 часов просрочки. Средняя равна (246 + 6) / 2 = 126 часов.
-- Выше средней только №9. Этот отчёт возьму для страницы приёмки в ДЗ 7.
WITH boundary AS (
    SELECT (DATE '2026-11-22' + 1)::timestamp AT TIME ZONE 'Asia/Vladivostok' AS cutoff
),
overdue AS (
    SELECT r.id AS order_id, r.employee_id, r.device_id,
           b.cutoff - r.promised_at AS delay
    FROM repair_orders AS r
    CROSS JOIN boundary AS b
    WHERE r.received_at < b.cutoff
      AND r.promised_at < b.cutoff
      AND (r.handed_over_at IS NULL OR r.handed_over_at >= b.cutoff)
      AND (r.cancelled_at IS NULL OR r.cancelled_at >= b.cutoff)
)
SELECT o.order_id, d.inventory_code, e.full_name AS employee_name,
       o.delay, o.delay > (SELECT AVG(delay) FROM overdue) AS above_average
FROM overdue AS o
JOIN employees AS e ON e.id = o.employee_id
JOIN devices AS d ON d.id = o.device_id
ORDER BY o.delay DESC, o.order_id;

-- 3. Когда в мастерской принимали и выдавали технику?
-- В ленте 40 событий, из них 24 приёма и 16 выдач.
-- По №2 устройство PK-002 приняли 1 ноября в 00:00 и выдали 4 ноября в 10:00.
-- По отменённой заявке №11 есть только приём.
SELECT r.received_at AT TIME ZONE 'Asia/Vladivostok' AS event_time,
       'Приём' AS event_type, r.id AS order_id, d.inventory_code
FROM repair_orders AS r
JOIN devices AS d ON d.id = r.device_id
UNION ALL
SELECT r.handed_over_at AT TIME ZONE 'Asia/Vladivostok',
       'Выдача', r.id, d.inventory_code
FROM repair_orders AS r
JOIN devices AS d ON d.id = r.device_id
WHERE r.handed_over_at IS NOT NULL
ORDER BY event_time, order_id, event_type;
