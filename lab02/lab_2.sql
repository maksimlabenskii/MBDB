INSERT INTO users (full_name, email, phone, created_at)
SELECT
    (ARRAY['Иван','Пётр','Анна','Мария','Сергей','Ольга','Дмитрий','Елена',
           'Алексей','Татьяна','Николай','Ирина','Андрей','Светлана'])[floor(random()*14 + 1)]
    || ' ' ||
    (ARRAY['Иванов','Петров','Смирнов','Кузнецов','Соколов','Попов','Лебедев',
           'Козлов','Новиков','Морозов','Волков','Орлов','Зайцев','Егоров'])[floor(random()*14 + 1)],
    'user' || g || '@example.com',
    '+7900' || LPAD(g::text, 7, '0'),
	now() - (random() * interval '730 days')
FROM generate_series(1, 1000) AS g;

INSERT INTO sellers (user_id, shop_name, description, created_at)
SELECT
    u.id,
    (ARRAY['Магазин','Лавка','Маркет','Торговая точка','Склад','База'])[floor(random()*6 + 1)]
        || ' #' || u.id,
    'Описание магазина пользователя ' || u.id,
    u.created_at + (random() * interval '30 days')
FROM (
    SELECT id, created_at FROM users ORDER BY random() LIMIT 100
) u;

INSERT INTO categories (name)
VALUES
    ('Электроника'), ('Одежда'), ('Книги'), ('Игрушки'), ('Спорт'),
    ('Косметика'), ('Продукты'), ('Мебель'), ('Авто'), ('Зоотовары');

INSERT INTO categories (parent_id, name)
SELECT
    (SELECT id FROM categories WHERE parent_id IS NULL ORDER BY random() LIMIT 1),
    'Подкатегория ' || g
FROM generate_series(1, 30) AS g;

INSERT INTO products (seller_id, category_id, title, description, price, is_active, created_at)
SELECT
    (SELECT id FROM sellers    ORDER BY random() LIMIT 1),
    (SELECT id FROM categories ORDER BY random() LIMIT 1),
    (ARRAY['Смартфон','Ноутбук','Книга','Футболка','Кроссовки','Кресло',
           'Кофе','Шампунь','Мяч','Корм для кота'])[floor(random()*10 + 1)]
        || ' ' || g,
    'Описание товара №' || g || '. ' || repeat('Ваня Телеш ', 3),
    ROUND((random() * 990 + 10)::numeric, 2),
    random() > 0.05,
    now() - (random() * interval '365 days')
FROM generate_series(1, 5000) AS g;

INSERT INTO stock (product_id, quantity, updated_at)
SELECT
    id,
    floor(random()*500)::int,
    now() - (random() * interval '30 days')
FROM products;

INSERT INTO addresses (user_id, city, street, house, apartment)
SELECT
    u.id,
    (ARRAY['Москва','Санкт-Петербург','Казань','Новосибирск','Екатеринбург',
           'Самара','Омск','Ростов-на-Дону','Уфа','Красноярск'])[floor(random()*10 + 1)],
    (ARRAY['ул. Ленина','пр. Мира','ул. Гагарина','ул. Пушкина',
           'ул. Советская','пр. Победы'])[floor(random()*6 + 1)],
    floor(random()*200 + 1)::text,
    CASE WHEN random() < 0.7
         THEN floor(random()*300 + 1)::text
         ELSE NULL                     
    END
FROM users u
CROSS JOIN generate_series(1, 2) AS s  
WHERE random() < 0.6;                    

INSERT INTO carts (user_id, created_at)
SELECT
    id,
    now() - (random() * interval '90 days')
FROM users
WHERE random() < 0.6;

INSERT INTO cart_items (cart_id, product_id, quantity)
SELECT
    (SELECT id FROM carts    ORDER BY random() LIMIT 1),
    (SELECT id FROM products ORDER BY random() LIMIT 1),
    floor(random()*5 + 1)::int
FROM generate_series(1, 2000)
ON CONFLICT (cart_id, product_id) DO NOTHING;

INSERT INTO orders (user_id, address_id, status, created_at)
SELECT
    a.user_id,
    a.id,
    (ARRAY['new','paid','processing','shipped','delivered','cancelled'])[floor(random()*6 + 1)],
    now() - (random() * interval '180 days')
FROM (
    SELECT id, user_id
    FROM addresses
    ORDER BY random()
    LIMIT LEAST(2000, (SELECT count(*) FROM addresses))
) a;

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    (SELECT id FROM orders   ORDER BY random() LIMIT 1),
    (SELECT id FROM products ORDER BY random() LIMIT 1),
    floor(random()*3 + 1)::int,
    ROUND((random() * 980 + 20)::numeric, 2)
FROM generate_series(1, 5000)
ON CONFLICT (order_id, product_id) DO NOTHING;

INSERT INTO payments (order_id, amount, status, paid_at)
SELECT
    o.id,
    COALESCE(
        (SELECT SUM(oi.quantity * oi.unit_price)
         FROM order_items oi WHERE oi.order_id = o.id),
        ROUND((random()*500 + 50)::numeric, 2)
    ),
    CASE
        WHEN o.status = 'cancelled' THEN 'refunded'
        WHEN random() < 0.1      THEN 'failed'
        WHEN o.status = 'new'    THEN 'pending'
        ELSE 'paid'
    END,
    CASE
        WHEN o.status IN ('paid','processing','shipped','delivered')
        THEN o.created_at + (random() * interval '1 hour')
        ELSE NULL
    END
FROM orders o;

INSERT INTO reviews (user_id, product_id, score, comment, created_at)
SELECT
    (SELECT id FROM users    ORDER BY random() LIMIT 1),
    (SELECT id FROM products ORDER BY random() LIMIT 1),
    floor(random()*5 + 1)::int,
    CASE WHEN random() < 0.3 THEN NULL
         ELSE (ARRAY['Отлично!','Нормально','Не понравилось','Супер',
                     'Рекомендую','Так себе','Буду заказывать ещё'])[floor(random()*7 + 1)]
    END,
    now() - (random() * interval '180 days')
FROM generate_series(1, 3000)
ON CONFLICT (user_id, product_id) DO NOTHING;

INSERT INTO deliveries (order_id, address_id, status, delivered_at)
SELECT
    o.id,
    o.address_id,
    CASE o.status
        WHEN 'delivered'  THEN 'delivered'
        WHEN 'shipped'    THEN 'in_transit'
        WHEN 'processing' THEN 'created'
        ELSE 'cancelled'
    END,
    CASE WHEN o.status = 'delivered'
         THEN o.created_at + (random() * interval '5 days')
         ELSE NULL
    END
FROM orders o
WHERE o.status IN ('shipped','delivered','processing','cancelled');