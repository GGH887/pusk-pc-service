# ДЗ 6. Загрузка заявок и отчёт за ноябрь

Проверял на PostgreSQL 18.7 в отдельной базе. Сначала выполнил [schema.sql](../schema.sql) и [seed.sql](../seed.sql). Для повторения в psql нужно подключиться к пустой тестовой базе из корня проекта и выполнить команды по порядку.

## 1. Импорт трёх заявок

В [orders.csv](orders.csv) первая строка содержит названия столбцов. Кодировка UTF-8, разделитель — запятая. Описание первой заявки взял в кавычки из-за запятой в тексте. Номера заявок база присваивает сама.

```sql
\i schema.sql
\i seed.sql

SELECT id FROM devices WHERE id IN (3, 23, 24);
SELECT id FROM employees WHERE id IN (3, 4);
SELECT COUNT(*) FROM repair_orders;

\copy repair_orders (device_id, employee_id, problem_description, received_at) FROM 'hw6/orders.csv' WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8')

SELECT COUNT(*) FROM repair_orders;
SELECT id, device_id, employee_id FROM repair_orders WHERE id > 24 ORDER BY id;
```

Все три устройства и оба приёмщика есть в базе. Предыдущую заявку на устройство №3 закрыли 5 ноября. До загрузки было 24 заявки, после — 27. Добавились №25, №26 и №27. Разница в 3 строки совпала с количеством записей в CSV без заголовка.

### Проверка ошибки

Отдельно загрузил CSV с одной ошибочной строкой. Для повтора в psql можно ввести его содержимое сразу после команды `\copy` до строки `\.` включительно. Этот шаг выполняется отдельно, с включённым автокоммитом.

```text
\copy repair_orders (device_id, employee_id, problem_description, received_at) FROM stdin WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8')
device_id,employee_id,problem_description,received_at
999,3,Не включается экран,2026-11-28 12:00:00+10
\.
```

PostgreSQL отклонил строку при проверке внешнего ключа.

```text
ERROR:  23503: insert or update on table "repair_orders" violates foreign key constraint "repair_orders_device_fk"
DETAIL:  Key (device_id)=(999) is not present in table "devices".
```

Устройства №999 в таблице `devices` нет. После ошибки ещё раз выполнил `SELECT COUNT(*) FROM repair_orders;` и получил те же **27 заявок**.

## 2. Экспорт отчёта

Взял первый запрос из [reports.sql](../reports.sql). Он показывает приёмщиков, у которых за ноябрь 2026 года было хотя бы три заявки. Чтобы повторно выгрузить результат и сохранить исходный [november.csv](november.csv), вывожу копию в `november_check.csv`.

```sql
CREATE TEMP VIEW november_report AS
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

SELECT * FROM november_report;
\copy (SELECT * FROM november_report) TO 'november_check.csv' WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8')
```

В SQL и CSV совпали все четыре строки и порядок столбцов — `month_start`, `employee_name`, `order_count`. Для проверки взял Веру Литвинову. До импорта у неё было две заявки, а с заявкой №25 стало три. Теперь она попадает в отчёт.

```csv
month_start,employee_name,order_count
2026-11-01,Вера Литвинова,3
```

## 3. Сравнение планов

На той же тестовой базе после импорта выполняю [index.sql](index.sql).

```sql
\i hw6/index.sql
```

Изначально у `repair_orders` есть первичный ключ по `id` и частичный индекс по `device_id` для открытых заявок. Для отбора по времени приёма проверил B-tree по `received_at`.

```sql
CREATE INDEX repair_orders_received_at_idx ON repair_orders (received_at);
```

Скрипт добавляет 50 000 отменённых заявок через `generate_series` и обновляет статистику обеих таблиц командой `ANALYZE`. Даты архива идут с 2020 года с шагом в час и заканчиваются в 2025 году. В обоих замерах один и тот же запрос на 50 027 заявках. В конце `ROLLBACK` убирает архив и индекс. В базе снова 27 заявок.

| Замер | Доступ к repair_orders | Заявок за ноябрь | Время всего запроса |
| --- | --- | ---: | ---: |
| До создания индекса | Seq Scan | 25 | 5,482 мс |
| После создания индекса | Index Scan | 25 | 0,087 мс |

[Оба плана EXPLAIN ANALYZE](plans.txt)

В первом плане PostgreSQL просмотрел таблицу целиком и отбросил 50 002 строки. За ноябрь подходит всего 0,05 % заявок. Во втором плане обе границы месяца попали в `Index Cond`, и PostgreSQL нашёл нужные строки через `repair_orders_received_at_idx`. После группировки и `HAVING` в обоих случаях остались четыре приёмщика. Время указано для одного запуска и зависит в том числе от кеша.
