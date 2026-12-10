SELECT
    id,
    category_id,
    title,
    price
FROM products
WHERE is_active = TRUE
ORDER BY id
LIMIT 5 OFFSET 5;

SELECT
    p.id AS product_id,
	p.title,
	p.price
FROM products p
LEFT JOIN reviews r ON r.product_id = p.id
WHERE r.id IS NULL;

SELECT 
	c.name AS category_name,
	COUNT(p.id) AS products_count,
	ROUND(AVG(p.price), 2) AS avg_price
FROM categories c
LEFT JOIN products p ON p.category_id = c.id
GROUP BY c.id, c.name
ORDER BY products_count DESC;

SELECT 
	s.shop_name,
	SUM(oi.quantity * oi.unit_price) AS total_revenue
FROM sellers s
JOIN products p ON p.seller_id = s.id
JOIN order_items oi ON oi.product_id = p.id
JOIN orders o ON o.id = oi.order_id
WHERE o.status IN ('paid', 'delivered')
GROUP BY s.id, s.shop_name
HAVING SUM(oi.quantity * oi.unit_price) < 600
ORDER BY total_revenue DESC;

SELECT title, price
FROM products
WHERE price > (SELECT AVG(price) FROM products);

SELECT id, full_name, email
FROM users
WHERE id IN (
	SELECT user_id FROM orders
);

SELECT p.title
FROM products p
WHERE EXISTS (
	SELECT 1
	FROM reviews r
	WHERE r.product_id = p.id AND r.score = 1
);

WITH seller_revenue AS (
	SELECT
		p.seller_id,
		SUM(oi.quantity * oi.unit_price) AS revenue
	FROM order_items oi
	JOIN products p ON p.id = oi.product_id
	JOIN orders o ON o.id = oi.order_id
	WHERE o.status = 'paid'
	GROUP BY p.seller_id
)
SELECT 
	s.shop_name,
	sr.revenue
FROM seller_revenue sr
JOIN sellers s ON s.id = sr.seller_id
ORDER BY sr.revenue DESC
LIMIT 10;

CREATE OR REPLACE VIEW v_category_stats AS 
SELECT 
	c.id AS category_id,
	c.name AS category_name,
	COUNT(p.id) AS total_products,
	COALESCE(ROUND(AVG(p.price), 2), 0) AS avg_product_price
FROM categories c
LEFT JOIN products p ON p.category_id = c.id AND p.is_active = TRUE
GROUP BY c.id, c.name;

SELECT * FROM v_category_stats
WHERE total_products > 0
ORDER BY avg_product_price DESC
LIMIT 5;

CREATE OR REPLACE VIEW v_product_catalog AS
SELECT
	p.id AS product_id,
	p.title,
	p.price,
	c.name AS category,
	s.shop_name AS seller,
	COALESCE(st.quantity, 0) AS stock_quantity,
	COALESCE(ROUND(AVG(r.score), 1), 0) AS avg_rating,
	COUNT(r.id) AS review_count
FROM products p
JOIN categories c ON c.id = p.category_id
JOIN sellers s ON s.id = p.seller_id
LEFT JOIN stock st ON st.product_id = p.id
LEFT JOIN reviews r ON r.product_id = p.id
WHERE p.is_active = TRUE
GROUP BY p.id, p.title, p.price, c.name, s.shop_name, st.quantity;

SELECT product_id, title, price, stock_quantity, avg_rating
FROM v_product_catalog
WHERE avg_rating >= 4.0
ORDER BY avg_rating;