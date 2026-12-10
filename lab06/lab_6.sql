-- Лабораторная № 5. Восстановлено по скриншотам отчёта.
-- Выполнять после create_tables.sql и insert_tables.sql, в той же схеме.
-- Для замеров «до» нужны таблицы без трёх индексов, создаваемых ниже.

ALTER TABLE products ADD COLUMN attributes JSONB DEFAULT '{}'::jsonb;

UPDATE products
SET attributes = '{"brand": "Apple", "color": "black", "memory": "256GB", "screen": "6.1"}'::jsonb
WHERE category_id = 1;

UPDATE products
SET attributes = '{"brand": "Nike", "size": "L", "material": "cotton", "color": "white"}'::jsonb
WHERE category_id = 2;

UPDATE products
SET attributes = '{"author": "Ivanov", "pages": 350, "language": "ru", "cover": "hard"}'::jsonb
WHERE category_id = 3;

SELECT id, title, attributes->>'brand' AS brand
FROM products WHERE attributes ? 'brand' LIMIT 5;

SELECT title, attributes->'memory'
FROM products WHERE category_id = 1;

SELECT id, title, attributes FROM products
WHERE attributes @> '{"brand": "Apple", "color": "black"}'::jsonb;

SELECT id, title FROM products WHERE attributes ? 'size';

-- Планы до индексации.
EXPLAIN ANALYZE
SELECT id, title FROM products
WHERE attributes @> '{"brand": "Apple"}'::jsonb;

EXPLAIN ANALYZE
SELECT c.name, COUNT(p.id) FROM products p
JOIN categories c ON c.id = p.category_id
WHERE p.price > 100 GROUP BY c.name;

CREATE INDEX idx_products_price ON products(price);
CREATE INDEX idx_products_category_id ON products(category_id);

EXPLAIN ANALYZE
SELECT c.name, COUNT(p.id) FROM products p
JOIN categories c ON c.id = p.category_id
WHERE p.price > 100 GROUP BY c.name;

CREATE INDEX idx_products_attributes_gin ON products USING GIN (attributes);

EXPLAIN ANALYZE
SELECT id, title FROM products
WHERE attributes @> '{"brand": "Apple"}'::jsonb;

-- Сравнение вставки с индексами и без них.
-- Обе партии откатываются. Индексы сохраняются. Identity может пропустить номера.
BEGIN;
SAVEPOINT before_insert;
EXPLAIN ANALYZE
INSERT INTO products (seller_id, category_id, title, description, price)
SELECT (g % 100) + 1, (g % 40) + 1, 'Тестовый товар ' || g, 'Описание', 100.00
FROM generate_series(1, 10000) AS g;
ROLLBACK TO SAVEPOINT before_insert;

DROP INDEX idx_products_price;
DROP INDEX idx_products_category_id;
DROP INDEX idx_products_attributes_gin;

EXPLAIN ANALYZE
INSERT INTO products (seller_id, category_id, title, description, price)
SELECT (g % 100) + 1, (g % 40) + 1, 'Тестовый товар ' || g, 'Описание', 100.00
FROM generate_series(1, 10000) AS g;
ROLLBACK;
