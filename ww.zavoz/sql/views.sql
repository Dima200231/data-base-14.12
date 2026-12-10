-- Отчётный период: последний полный календарный год исходного архива.
CREATE VIEW reporting.seller_health AS
WITH seller_orders AS (
    SELECT i.seller_id, o.order_id, o.status, o.delivered_at, o.estimated_at,
           sum(i.price) AS item_value
    FROM market.order_items i
    JOIN market.orders o USING (order_id)
    WHERE o.purchased_at >= DATE '2017-01-01' AND o.purchased_at < DATE '2018-01-01'
    GROUP BY i.seller_id, o.order_id
), seller_totals AS (
    SELECT seller_id, count(*) AS orders_count,
           sum(item_value) FILTER (WHERE status = 'delivered') AS delivered_gmv,
           count(*) FILTER (WHERE status IN ('canceled','unavailable')
                               OR (status = 'delivered' AND delivered_at::date > estimated_at::date)) AS bad_count,
           count(*) FILTER (WHERE status IN ('canceled','unavailable')
                               OR (status = 'delivered' AND delivered_at IS NOT NULL)) AS evaluated_count
    FROM seller_orders
    GROUP BY seller_id
)
SELECT s.seller_id, s.state, coalesce(t.orders_count, 0) AS orders_count,
       coalesce(t.delivered_gmv, 0) AS delivered_gmv,
       coalesce(t.bad_count, 0) AS bad_count,
       coalesce(t.evaluated_count, 0) AS evaluated_count,
       t.bad_count::numeric / nullif(t.evaluated_count, 0) AS bad_share,
       reporting.risk_band(t.bad_count::numeric / nullif(t.evaluated_count, 0)) AS risk
FROM market.sellers s
LEFT JOIN seller_totals t USING (seller_id);

CREATE FUNCTION reporting.seller_risk(p_seller_id uuid) RETURNS text
LANGUAGE plpgsql STABLE SET search_path = pg_catalog AS $$
DECLARE
    result text;
BEGIN
    SELECT risk INTO result FROM reporting.seller_health WHERE seller_id = p_seller_id;
    RETURN result;
END;
$$;

CREATE MATERIALIZED VIEW reporting.seller_risk_mart AS
SELECT state, risk, count(*) AS sellers_count, sum(orders_count)::bigint AS seller_orders,
       sum(delivered_gmv) AS delivered_gmv_brl, sum(bad_count)::bigint AS problem_orders,
       sum(evaluated_count)::bigint AS evaluated_orders
FROM reporting.seller_health
GROUP BY state, risk
HAVING count(*) >= 5
WITH NO DATA;

CREATE UNIQUE INDEX seller_risk_mart_key ON reporting.seller_risk_mart (state, risk);

