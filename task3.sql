-- ============================================================================
-- ЗАДАНИЕ №3. Хранимые процедуры и функции, Триггеры
-- ============================================================================

-- 1. Создание спец. таблицы
CREATE TABLE spec (
    id          integer PRIMARY KEY,
    table_name  text NOT NULL,
    column_name text NOT NULL,
    max_value   integer NOT NULL,
    UNIQUE (table_name, column_name)
);

-- 2. Добавление записи (1, spec, id, 1)
INSERT INTO spec (id, table_name, column_name, max_value)
VALUES (1, 'spec', 'id', 1);

-- 3. Создание хранимой процедуры (ХП)
-- 3.1. Триггерная функция
CREATE OR REPLACE FUNCTION triggernai_f()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_table_name  text;
    v_column_name text;
    v_new_val     integer;
    v_old_max     integer;
BEGIN
    v_table_name  := TG_ARGV[0];
    v_column_name := TG_ARGV[1];

    EXECUTE format('SELECT ($1).%I', v_column_name)
    INTO v_new_val
    USING NEW;

    SELECT max_value INTO v_old_max
    FROM spec
    WHERE table_name = v_table_name
      AND column_name = v_column_name;

    IF v_new_val IS NOT NULL AND v_new_val > v_old_max THEN
        UPDATE spec
        SET max_value = v_new_val
        WHERE table_name = v_table_name
          AND column_name = v_column_name;
    END IF;

    RETURN NEW;
END;
$$;

-- 3.2. Основная функция
CREATE OR REPLACE FUNCTION ocnovn_f(
    p_table_name  text,
    p_column_name text
)
RETURNS integer
LANGUAGE plpgsql
AS $$
DECLARE
    v_current_max  integer;
    v_new_value    integer;
    v_new_spec_id  integer;
    v_trigger_name text;
    v_sql          text;
    v_exists       boolean;
BEGIN
    SELECT max_value INTO v_current_max
    FROM spec
    WHERE table_name = p_table_name
      AND column_name = p_column_name;

    IF FOUND THEN
        v_new_value := v_current_max + 1;
        UPDATE spec
        SET max_value = v_new_value
        WHERE table_name = p_table_name
          AND column_name = p_column_name;
        RETURN v_new_value;
    END IF;

    v_sql := format(
        'SELECT COALESCE(MAX(%I), 0) FROM %I',
        p_column_name, p_table_name
    );
    EXECUTE v_sql INTO v_current_max;

    IF v_current_max IS NULL THEN
        v_current_max := 0;
    END IF;

    v_new_value := v_current_max + 1;

    v_new_spec_id := ocnovn_f('spec', 'id');

    INSERT INTO spec (id, table_name, column_name, max_value)
    VALUES (v_new_spec_id, p_table_name, p_column_name, v_new_value);

    v_trigger_name := 'trg_sync_' || p_table_name || '_' || p_column_name;

    SELECT EXISTS (
        SELECT 1 FROM pg_trigger WHERE tgname = v_trigger_name
    ) INTO v_exists;

    IF NOT v_exists THEN
        v_sql := format(
            'CREATE TRIGGER %I
             AFTER INSERT OR UPDATE OF %I ON %I
             FOR EACH ROW
             EXECUTE FUNCTION triggernai_f(%L, %L)',
            v_trigger_name,
            p_column_name,
            p_table_name,
            p_table_name,
            p_column_name
        );
        EXECUTE v_sql;
    END IF;

    RETURN v_new_value;
END;
$$;

-- 4. Вызов ХП с параметрами 'spec', 'id'. Должно вернуть 2
SELECT ocnovn_f('spec', 'id');

-- 5. Распечатка содержимого spec
SELECT * FROM spec;

-- 6. Вызов ХП с параметрами 'spec', 'id'. Должно вернуть 3
SELECT ocnovn_f('spec', 'id');

-- 7. Распечатка содержимого spec
SELECT * FROM spec;

-- 8. Создание новой таблицы test
CREATE TABLE test (
    id integer
);

-- 9. Добавление в таблицу test записи (10)
INSERT INTO test (id) VALUES (10);

-- 10. Вызов ХП с параметрами 'test', 'id'. Должно вернуть 11
SELECT ocnovn_f('test', 'id');

-- 11. Распечатка содержимого spec
SELECT * FROM spec ORDER BY id;

-- 12. Вызов ХП с параметрами 'test', 'id'. Должно вернуть 12
SELECT ocnovn_f('test', 'id');

-- 13. Распечатка содержимого spec
SELECT * FROM spec ORDER BY id;

-- 14. Создание таблицы test2
CREATE TABLE test2 (
    num_value1 integer,
    num_value2 integer
);

-- 15. Вызов ХП с параметрами 'test2', 'num_value1'. Должно вернуть 1
SELECT ocnovn_f('test2', 'num_value1');

-- 16. Распечатка содержимого spec
SELECT * FROM spec ORDER BY id;

-- 17. Вызов ХП с параметрами 'test2', 'num_value1'. Должно вернуть 2
SELECT ocnovn_f('test2', 'num_value1');

-- 18. Распечатка содержимого spec
SELECT * FROM spec ORDER BY id;

-- 19. Добавление в таблицу 'test2' записи (2, 13)
INSERT INTO test2 (num_value1, num_value2) VALUES (2, 13);

-- 20. Вызов ХП с параметрами 'test2', 'num_value2'. Должно вернуть 14
SELECT ocnovn_f('test2', 'num_value2');

-- 21. Распечатка содержимого spec
SELECT * FROM spec ORDER BY id;

-- 22. Вызов ХП с параметрами 'test2', 'num_value1' 5 раз
SELECT ocnovn_f('test2', 'num_value1') FROM generate_series(1, 5);

-- 23. Распечатка содержимого spec
SELECT * FROM spec ORDER BY id;

-- ============================================================================
-- ПРОВЕРКА ТРИГГЕРА (Обход функции)
-- ============================================================================

-- Проверка 1: Вставляем 100 (больше текущего максимума 12). Триггер должен поднять до 100.
INSERT INTO test (id) VALUES (100);
SELECT * FROM spec WHERE table_name = 'test' AND column_name = 'id';

-- Проверка 2: Обновляем значение на 50 (больше текущего 7). Триггер должен поднять до 50.
UPDATE test2 SET num_value1 = 50 WHERE num_value1 = 2;
SELECT * FROM spec WHERE table_name = 'test2' AND column_name = 'num_value1';

-- Проверка 3: Вставляем 5 (меньше текущего 100). Триггер не должен ничего менять.
INSERT INTO test (id) VALUES (5);
SELECT * FROM spec WHERE table_name = 'test' AND column_name = 'id';

-- ============================================================================
-- 24. Удаление ХП
-- ============================================================================
DROP FUNCTION IF EXISTS ocnovn_f(text, text) CASCADE;
DROP FUNCTION IF EXISTS triggernai_f() CASCADE;

-- ============================================================================
-- 25. Удаление таблиц
-- ============================================================================
DROP TABLE IF EXISTS test2 CASCADE;
DROP TABLE IF EXISTS test CASCADE;
DROP TABLE IF EXISTS spec CASCADE;
