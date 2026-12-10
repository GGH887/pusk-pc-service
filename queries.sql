-- Вывожу 10 последних заявок, чтобы приёмщик сразу видел, кто и что принёс.
-- На тестовых данных первой идёт заявка №24, последней — №15.
-- В ДЗ 7 покажу этот список на странице приёмки.
SELECT r.id AS order_id, r.received_at, d.inventory_code, d.model,
       c.full_name AS client_name, e.full_name AS employee_name
FROM repair_orders AS r
JOIN devices AS d ON d.id = r.device_id
JOIN clients AS c ON c.id = d.client_id
JOIN employees AS e ON e.id = r.employee_id
ORDER BY r.received_at DESC, r.id DESC
LIMIT 10;

-- Ищу по названию модели среди заявок, которые ещё в работе.
-- По 'lenovo' нашлись заявки №21 и №23, а по 'asus' — только №9.
WITH input(fragment) AS (VALUES ('lenovo'))
SELECT r.id AS order_id, d.inventory_code, d.model, r.problem_description
FROM repair_orders AS r
JOIN devices AS d ON d.id = r.device_id
CROSS JOIN input
WHERE d.model ILIKE '%' || input.fragment || '%'
  AND r.handed_over_at IS NULL AND r.cancelled_at IS NULL
ORDER BY r.id;

-- Смотрю, сколько дней ноутбук PK-001 провёл в мастерской по каждой заявке.
-- По заявке №1 его выдали через 3 дня. По №23 даты выдачи пока нет,
-- поэтому считаю до 10 декабря 2026 года. Получается 10 дней в работе.
WITH input(inventory_code, report_date) AS (VALUES ('PK-001', DATE '2026-12-10')),
history AS (
    SELECT r.id, i.report_date,
           (r.received_at AT TIME ZONE 'Asia/Vladivostok')::date AS received_date,
           (r.handed_over_at AT TIME ZONE 'Asia/Vladivostok')::date AS handover_date,
           (r.cancelled_at AT TIME ZONE 'Asia/Vladivostok')::date AS cancel_date
    FROM input AS i
    JOIN devices AS d ON d.inventory_code = i.inventory_code
    JOIN repair_orders AS r ON r.device_id = d.id
)
SELECT id AS order_id, received_date,
       CASE WHEN COALESCE(handover_date, cancel_date) IS NULL
                  OR COALESCE(handover_date, cancel_date) > report_date THEN 'В работе'
            WHEN handover_date IS NULL THEN 'Отменено'
            ELSE 'Выдано' END AS status,
       LEAST(COALESCE(handover_date, cancel_date, report_date), report_date)
           - received_date AS days_in_workshop
FROM history
WHERE received_date <= report_date
ORDER BY received_date DESC, id DESC;
