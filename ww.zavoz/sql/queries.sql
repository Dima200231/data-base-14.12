-- 1. Топ-5 продавцов по стоимости товаров доставленных заказов за 2017 год.
-- Число проблемных заказов и риск относятся к тому же периоду.
WITH top_sellers AS (
    SELECT * FROM reporting.seller_health
    WHERE delivered_gmv > 0
    ORDER BY delivered_gmv DESC, seller_id LIMIT 5
)
SELECT t.seller_id, s.state, t.delivered_gmv AS gmv_brl, t.orders_count, t.bad_count, t.risk
FROM top_sellers t JOIN market.sellers s USING (seller_id)
ORDER BY gmv_brl DESC, t.seller_id;

-- 2. Стоимость и оплата ниже порога 80%. Агрегаты раздельны, чтобы JOIN не умножал суммы.
WITH charges AS (
    SELECT order_id, sum(price + freight) AS due
    FROM market.order_items GROUP BY order_id
), paid AS (
    SELECT order_id, sum(amount) AS paid FROM market.payments GROUP BY order_id
)
SELECT c.order_id, o.status, c.due, coalesce(p.paid, 0) AS paid,
       round(100 * coalesce(p.paid, 0) / c.due, 2) AS paid_pct
FROM charges c
JOIN market.orders o USING (order_id)
LEFT JOIN paid p USING (order_id)
WHERE c.due > 0 AND coalesce(p.paid, 0) < c.due * 0.80
ORDER BY paid_pct, c.order_id;

-- 3. Продажи по категориям за сентябрь 2017. DATE-границы используют B-tree по purchased_at.
SELECT coalesce(p.category_name, 'sem_categoria') AS category, count(*) AS items,
       sum(i.price) AS gmv_brl
FROM market.orders o
JOIN market.order_items i USING (order_id)
JOIN market.products p USING (product_id)
WHERE o.purchased_at >= DATE '2017-09-01' AND o.purchased_at < DATE '2017-10-01'
  AND o.status = 'delivered'
GROUP BY 1
ORDER BY gmv_brl DESC;

-- 4. Витрина по штатам. Знаменатель учитывает только заказы с определённым исходом.
-- Обновление от имени владельца или olist_admin:
-- REFRESH MATERIALIZED VIEW CONCURRENTLY reporting.seller_risk_mart;
SELECT state, risk, sellers_count, seller_orders, delivered_gmv_brl,
       round(100.0 * problem_orders / nullif(evaluated_orders, 0), 2) AS bad_pct
FROM reporting.seller_risk_mart
ORDER BY state, risk;

-- 5. Месячная динамика одного продавца, сравнение с предыдущим активным месяцем.
WITH monthly AS (
    SELECT date_trunc('month', o.purchased_at)::date AS month, sum(i.price) AS gmv
    FROM market.order_items i
    JOIN market.orders o USING (order_id)
    WHERE i.seller_id = '48436dade18ac8b2bce089ec2a041202' AND o.status = 'delivered'
    GROUP BY 1
)
SELECT month, gmv, gmv - lag(gmv) OVER (ORDER BY month) AS change_brl
FROM monthly ORDER BY month;

-- 6. Варианты написания города и покрытие координатами заданного почтового префикса.
SELECT state, city, count(*) AS observations, avg(latitude) AS lat, avg(longitude) AS lng
FROM market.geo_observations
WHERE zip_prefix = '01037'
GROUP BY state, city ORDER BY observations DESC, state, city;

-- 7. Заказы с крупным отдельным платежом картой, по штату доставки.
SELECT c.state, count(DISTINCT p.order_id) AS orders, sum(p.amount) AS qualifying_paid_brl
FROM market.payments p
JOIN market.orders o USING (order_id)
JOIN market.customers c USING (customer_id)
WHERE p.method = 'credit_card' AND p.amount >= 1500
GROUP BY c.state ORDER BY qualifying_paid_brl DESC;

-- 8. Сколько единичных оценок получено за первую неделю августа 2018, по виду заказа.
SELECT o.status, count(*) AS reviews, count(DISTINCT r.order_id) AS orders
FROM market.reviews r JOIN market.orders o USING (order_id)
WHERE r.score = 1 AND r.answered_at >= DATE '2018-08-01' AND r.answered_at < DATE '2018-08-08'
GROUP BY o.status ORDER BY reviews DESC, o.status;

