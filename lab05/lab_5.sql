-- Лабораторная № 6. Восстановлено по скриншотам отчёта.
-- Запускать после исходных create_tables.sql и insert_tables.sql в той же схеме.
-- Используется исходная колонка orders.address_id. Показательные вызовы внизу.

CREATE OR REPLACE FUNCTION place_order(p_user_id INT, p_product_id INT, p_quantity INT)
RETURNS INT AS $$
DECLARE
    v_order_id INT;
    v_price NUMERIC(12,2);
    v_current_stock INT;
    v_address_id INT;
BEGIN
    SELECT price INTO v_price FROM products WHERE id = p_product_id;
    IF v_price IS NULL THEN
        RAISE EXCEPTION 'ТОВАР с id=% НЕ БЫЛ НАЙДЕН', p_product_id;
    END IF;

    SELECT quantity INTO v_current_stock FROM stock
    WHERE product_id = p_product_id FOR UPDATE;
    IF v_current_stock IS NULL THEN
        RAISE EXCEPTION 'ДЛЯ ТОВАРА id=% НЕТ ЗАПИСИ НА СКЛАДЕ', p_product_id;
    END IF;
    IF v_current_stock < p_quantity THEN
        RAISE EXCEPTION 'НЕДОСТАТОЧНО ТОВАРА НА СКЛАДЕ: ЗАПРОШЕНО %, В НАЛИЧИИ %',
            p_quantity, v_current_stock;
    END IF;

    SELECT id INTO v_address_id FROM addresses WHERE user_id = p_user_id LIMIT 1;
    IF v_address_id IS NULL THEN
        RAISE EXCEPTION 'У пользователя id=% нет сохраненного адреса', p_user_id;
    END IF;

    INSERT INTO orders (user_id, address_id, status)
    VALUES (p_user_id, v_address_id, 'new') RETURNING id INTO v_order_id;

    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
    VALUES (v_order_id, p_product_id, p_quantity, v_price);

    UPDATE stock SET quantity = quantity - p_quantity WHERE product_id = p_product_id;
    RETURN v_order_id;
EXCEPTION
    WHEN OTHERS THEN
        RAISE EXCEPTION 'Ошибка при оформлении заказа: %', SQLERRM;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION get_seller_revenue(p_seller_id INT, p_start_date DATE, p_end_date DATE)
RETURNS NUMERIC(12,2) AS $$
DECLARE
    v_total_revenue NUMERIC(12,2);
    v_orders_count INT;
    v_seller_name VARCHAR(255);
BEGIN
    SELECT shop_name INTO v_seller_name FROM sellers WHERE id = p_seller_id;
    IF v_seller_name IS NULL THEN
        RAISE EXCEPTION 'Продавец с id=% не найден', p_seller_id;
    END IF;

    SELECT COALESCE(SUM(oi.quantity * oi.unit_price), 0), COUNT(DISTINCT o.id)
    INTO v_total_revenue, v_orders_count
    FROM products p
    JOIN order_items oi ON oi.product_id = p.id
    JOIN orders o ON o.id = oi.order_id
    WHERE p.seller_id = p_seller_id
      AND o.status IN ('paid', 'delivered')
      AND o.created_at >= p_start_date
      AND o.created_at < (p_end_date + INTERVAL '1 day');

    IF v_total_revenue = 0 THEN
        RAISE NOTICE 'У продавца "%" не было продаж за указанный период', v_seller_name;
    END IF;
    RETURN v_total_revenue;
END;
$$ LANGUAGE plpgsql;

CREATE TABLE product_price_audit (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL,
    old_price NUMERIC(12,2),
    new_price NUMERIC(12,2),
    changed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION log_product_price_change()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.price IS DISTINCT FROM NEW.price THEN
        INSERT INTO product_price_audit (product_id, old_price, new_price)
        VALUES (NEW.id, OLD.price, NEW.price);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_price_change
AFTER UPDATE OF price ON products
FOR EACH ROW EXECUTE FUNCTION log_product_price_change();

ALTER TABLE products ADD COLUMN rating NUMERIC(3,2) DEFAULT 0;

CREATE OR REPLACE FUNCTION refresh_product_rating()
RETURNS TRIGGER AS $$
DECLARE
    v_product_id BIGINT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_product_id := OLD.product_id;
    ELSE
        v_product_id := NEW.product_id;
    END IF;

    -- 0 восстановлен как значение для товара без отзывов.
    UPDATE products
    SET rating = COALESCE(
        (SELECT ROUND(AVG(score), 2) FROM reviews WHERE product_id = v_product_id),
        0
    )
    WHERE id = v_product_id;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_rating_insert AFTER INSERT ON reviews
FOR EACH ROW EXECUTE FUNCTION refresh_product_rating();

CREATE TRIGGER trg_rating_update AFTER UPDATE OF score ON reviews
FOR EACH ROW EXECUTE FUNCTION refresh_product_rating();

CREATE TRIGGER trg_rating_delete AFTER DELETE ON reviews
FOR EACH ROW EXECUTE FUNCTION refresh_product_rating();

/*
Демонстрации из отчёта. Выполняйте выбранный пример отдельно в pgAdmin.
Для примеров оформления нужны указанные адреса и достаточный остаток товара.
Для примера рейтинга пары (user_id, product_id) должны отсутствовать в reviews.

1. Успешная транзакция.
BEGIN;
WITH new_order AS (
    INSERT INTO orders (user_id, address_id, status)
    VALUES (1, 1, 'new')
    RETURNING id
)
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT id, 1, 2, 1550.00 FROM new_order;
UPDATE stock SET quantity = quantity - 2 WHERE product_id = 1;
COMMIT;

2. Намеренная ошибка и откат. В pgAdmin запускайте команды по очереди.
SELECT product_id, quantity FROM stock WHERE product_id = 1;
BEGIN;
UPDATE stock SET quantity = quantity - 1 WHERE product_id = 1;
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
VALUES (1, 1, -5, 1550.00);
SELECT product_id, quantity FROM stock WHERE product_id = 1;
ROLLBACK;
SELECT product_id, quantity FROM stock WHERE product_id = 1;

3. Вызовы функций.
SELECT place_order(5, 1, 2);
SELECT place_order(5, 1, 9999);
SELECT get_seller_revenue(1, '2020-01-01', '2026-12-31');

4. Аудит изменения цены.
UPDATE products SET price = 2000.00 WHERE id = 1;
SELECT * FROM product_price_audit;

5. Пересчёт рейтинга.
INSERT INTO reviews (user_id, product_id, score)
VALUES (2, 1, 5), (3, 1, 4), (4, 1, 3);
SELECT id, title, rating FROM products WHERE id = 1;
*/
