SELECT 
	c.name AS category_name,
	p.title AS product_title,
	p.price,
	ROW_NUMBER() OVER (PARTITION BY p.category_id ORDER BY p.price DESC) AS rn,
	RANK() OVER (PARTITION BY p.category_id ORDER BY p.price DESC) AS rnk,
	DENSE_RANK() OVER (PARTITION BY p.category_id ORDER BY p.price DESC) AS d_rnk
FROM products p
JOIN categories c ON c.id = p.category_id
ORDER BY c.name, p.price DESC;

WITH ranked_products AS (
	SELECT
		c.name AS category_name,
		p.title AS product_name,
		p.price,
		ROW_NUMBER() OVER (
			PARTITION BY p.category_id
			ORDER BY p.price DESC
		) AS rn
	FROM products p
	JOIN categories c ON c.id = p.category_id
)
SELECT
	category_name,
	product_name,
	price,
	rn
FROM ranked_products
WHERE rn <= 3
ORDER BY category_name, rn;

SELECT
	o.created_at::date AS day,
	SUM(oi.quantity * oi.unit_price) AS day_revenue,
	SUM(SUM(oi.quantity * oi.unit_price)) OVER (
		ORDER BY o.created_at::date
	) AS running_total
FROM orders o
JOIN order_items oi ON oi.order_id = o.id
WHERE o.status IN ('paid', 'delivered')
GROUP BY o.created_at::date
ORDER BY day;

WITH seller_revenue AS (
	SELECT
		c.id AS category_id,
		s.shop_name AS seller,
		c.name AS category,
		SUM(oi.quantity * oi.unit_price) AS revenue
	FROM order_items oi
	JOIN products p ON p.id = oi.product_id
	JOIN sellers s ON s.id = p.seller_id
	JOIN categories c ON c.id = p.category_id
	JOIN orders o ON o.id = oi.order_id
	WHERE o.status IN ('paid', 'delivered')
	GROUP BY c.id, c.name, s.id, s.shop_name
)
SELECT
	category,
	seller,
	revenue,
	SUM(revenue) OVER (PARTITION BY category_id) AS category_total_revenue,
	ROUND(
		(revenue / SUM(revenue) OVER (PARTITION BY category_id)) * 100, 2
		) AS seller_revenue_percent
FROM seller_revenue
ORDER BY category, seller_revenue_percent DESC;

WITH daily_revenue AS (
	SELECT
		o.created_at::date AS day,
		SUM(oi.quantity * oi.unit_price) AS revenue
	FROM orders o
	JOIN order_items oi ON oi.order_id = o.id
	WHERE o.status IN ('paid', 'delivered')
	GROUP BY o.created_at::date
)
SELECT
	day,
	revenue,
	LAG(revenue) OVER (ORDER BY day) AS prev_revenue,
	revenue - LAG(revenue) OVER (ORDER BY day) AS diff_with_prev,
	LEAD(revenue) OVER (ORDER BY day) AS next_revenue,
	revenue - LEAD(revenue) OVER (ORDER BY day) AS diff_with_next
FROM daily_revenue
ORDER BY day;

SELECT
	c.name AS category,
	p.title,
	p.price
FROM products p
JOIN categories c ON c.id = p.category_id
WHERE p.price IN (
	SELECT price FROM products p2
	WHERE p2.category_id = p.category_id
	ORDER BY price DESC
	LIMIT 3
)
ORDER BY category, price DESC;
