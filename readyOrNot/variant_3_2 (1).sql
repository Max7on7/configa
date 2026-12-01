-- Вариант 3_2. Выполнить целиком в PostgreSQL после P3.sql.

BEGIN;

-- Задание 1. Нормализация названий категорий.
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

DROP TRIGGER IF EXISTS trg_normalize_category_name ON Categories;

CREATE TRIGGER trg_normalize_category_name
BEFORE INSERT OR UPDATE ON Categories
FOR EACH ROW
EXECUTE FUNCTION normalize_category_name();

-- Задание 2. Добавление товара.
CREATE OR REPLACE PROCEDURE add_product(
    p_name varchar,
    p_category_id integer,
    p_sku varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM 1
    FROM Categories AS c
    WHERE c.category_id = p_category_id
    FOR KEY SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Категория с указанным идентификатором не найдена';
    END IF;

    INSERT INTO Products (name, category_id, sku)
    VALUES (p_name, p_category_id, p_sku)
    ON CONFLICT (sku) DO NOTHING;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Товар с таким артикулом (SKU) уже существует';
    END IF;
END;
$$;

-- Задание 3. Список заказов пользователя через курсор.
CREATE OR REPLACE PROCEDURE list_orders_by_user_cursor(p_user_id integer)
LANGUAGE plpgsql
AS $$
DECLARE
    user_orders CURSOR FOR
        SELECT o.order_id, o.created_at, o.status
        FROM Orders AS o
        WHERE o.user_id = p_user_id
        ORDER BY o.order_id;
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

COMMIT;

-- Демонстрация. Ожидаемые исключения перехватываются после прерывания
-- соответствующей команды, чтобы файл можно было запустить целиком.
-- В конце откатываются демонстрационные записи.
BEGIN;
SET LOCAL client_min_messages = notice;

-- 1. Оба запроса запускаются вместе. После перехвата ошибки тестовая
-- категория откатывается, даже если этот блок запущен отдельно.
DO $$
DECLARE
    demo_category_id integer;
    demo_name varchar;
BEGIN
    INSERT INTO Categories (name)
    VALUES ('   Канцелярия (демо 3_2)   ')
    RETURNING category_id, name INTO demo_category_id, demo_name;

    IF demo_name IS DISTINCT FROM 'Канцелярия (демо 3_2)' THEN
        RAISE EXCEPTION 'Триггер не обрезал пробелы: «%»', demo_name;
    END IF;
    RAISE NOTICE 'Название после INSERT: «%»', demo_name;

    UPDATE Categories
    SET name = '   '
    WHERE category_id = demo_category_id;

    RAISE EXCEPTION 'Ожидалось, что триггер прервёт UPDATE';
EXCEPTION
    WHEN raise_exception THEN
        IF SQLERRM <> 'Название категории не может быть пустым' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'Ожидаемая ошибка: %', SQLERRM;
END;
$$;

-- 2. Категория 1 («Электроника») существует в P3.sql.
CALL add_product('Клавиатура', 1, 'SKU-DEMO-3-2');

SELECT product_id, name, category_id, sku
FROM Products
WHERE sku = 'SKU-DEMO-3-2';

-- 2. Повторный артикул прерывает вызов.
DO $$
BEGIN
    CALL add_product('Другая клавиатура', 1, 'SKU-DEMO-3-2');

    RAISE EXCEPTION 'Ожидалось, что процедура отклонит повторный SKU';
EXCEPTION
    WHEN raise_exception THEN
        IF SQLERRM <> 'Товар с таким артикулом (SKU) уже существует' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'Ожидаемая ошибка: %', SQLERRM;
END;
$$;

-- 3. Добавляем тестовый заказ к двум заказам пользователя 1 из P3.sql.
-- Адрес 1 принадлежит пользователю 1.
INSERT INTO Orders (user_id, address_id, created_at, status)
VALUES (1, 1, TIMESTAMP '2025-10-09 14:00:00', 'NEW');

CALL list_orders_by_user_cursor(1);

-- В исходных данных у пользователя 3 заказов нет.
CALL list_orders_by_user_cursor(3);

ROLLBACK;
