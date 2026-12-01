-- Вариант 3_2. Выполнить после P3.sql.
-- Завершаем предыдущую транзакцию, если она осталась прерванной.
ROLLBACK;

BEGIN;

-- Удаляем записи предыдущей демонстрации.
DELETE FROM Products
WHERE sku = 'SKU-DEMO-3-2';

DELETE FROM Categories
WHERE name = 'Канцелярия (демо 3_2)';

DELETE FROM Orders
WHERE user_id = 1
  AND address_id = 1
  AND created_at = TIMESTAMP '2025-10-09 14:00:00'
  AND status = 'NEW';

DROP TRIGGER IF EXISTS trg_normalize_category_name ON Categories;

-- 1. Триггер нормализации названия категории.

CREATE OR REPLACE FUNCTION normalize_category_name()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.name := TRIM(NEW.name);
    IF NEW.name IS NULL OR NEW.name = '' THEN
        RAISE EXCEPTION 'Название категории не может быть пустым';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_normalize_category_name
BEFORE INSERT OR UPDATE ON Categories
FOR EACH ROW
EXECUTE FUNCTION normalize_category_name();

-- Успешный UPDATE возвращает «Электроника» без пробелов.
UPDATE Categories
SET name = '   Электроника   '
WHERE name = 'Электроника'
RETURNING name;

-- Проверка ошибки. Выполнить отдельно после запуска файла.
-- UPDATE Categories SET name = '   ' WHERE name = 'Электроника';

-- 2. Процедура добавления товара.

CREATE OR REPLACE PROCEDURE add_product(
    p_name varchar,
    p_category_id integer,
    p_sku varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM Categories WHERE category_id = p_category_id) THEN
        RAISE EXCEPTION 'Категория с указанным идентификатором не найдена';
    END IF;

    IF EXISTS (SELECT 1 FROM Products WHERE sku = p_sku) THEN
        RAISE EXCEPTION 'Товар с таким артикулом (SKU) уже существует';
    END IF;

    INSERT INTO Products (name, category_id, sku)
    VALUES (p_name, p_category_id, p_sku);
END;
$$;

CALL add_product('Клавиатура', 1, 'SKU-DEMO-3-2');

-- Проверка ошибки. Выполнить отдельно после запуска файла.
-- CALL add_product('Другая клавиатура', 1, 'SKU-100');

-- 3. Процедура вывода заказов через курсор.

CREATE OR REPLACE PROCEDURE list_orders_by_user_cursor(p_user_id integer)
LANGUAGE plpgsql
AS $$
DECLARE
    user_orders CURSOR FOR
        SELECT order_id, created_at, status
        FROM Orders
        WHERE user_id = p_user_id
        ORDER BY order_id;
    order_row record;
BEGIN
    FOR order_row IN user_orders LOOP
        RAISE NOTICE 'Заказ № %, дата создания: %, статус: %',
            order_row.order_id, order_row.created_at, order_row.status;
    END LOOP;

    IF NOT FOUND THEN
        RAISE NOTICE 'Заказы у данного пользователя не найдены';
    END IF;
END;
$$;

INSERT INTO Orders (user_id, address_id, created_at, status)
VALUES (1, 1, TIMESTAMP '2025-10-09 14:00:00', 'NEW');

CALL list_orders_by_user_cursor(1);
CALL list_orders_by_user_cursor(3);

COMMIT;
