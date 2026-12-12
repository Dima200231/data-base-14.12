\set ON_ERROR_STOP on
-- Запуск владельцем стенда после импорта. Все тестовые изменения откатываются.
BEGIN;
SELECT count(*) AS geo_rows FROM market.geo_observations;

SET LOCAL ROLE olist_analyst;
SELECT count(*) AS visible_groups FROM reporting.seller_risk_mart;
DO $$
BEGIN
    BEGIN
        PERFORM 1 FROM market.customers LIMIT 1;
        RAISE EXCEPTION 'Аналитик получил доступ к клиентам';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'ОК: аналитик не может читать клиентов (42501)';
    END;
    BEGIN
        PERFORM 1 FROM reporting.seller_health LIMIT 1;
        RAISE EXCEPTION 'Аналитик получил доступ к отдельным продавцам';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'ОК: аналитик не может читать пообъектную витрину (42501)';
    END;
END $$;

SET LOCAL ROLE olist_operator;
DO $$
DECLARE
    selected_order uuid;
    bought_at timestamp;
BEGIN
    SELECT order_id, purchased_at INTO STRICT selected_order, bought_at
    FROM market.orders ORDER BY order_id LIMIT 1;
    BEGIN
        UPDATE market.orders SET delivered_at = bought_at - INTERVAL '1 day'
        WHERE order_id = selected_order;
        RAISE EXCEPTION 'Триггер пропустил невозможную дату доставки';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'ОК: невозможная дата отклонена (23514)';
    END;
    UPDATE market.orders SET delivered_at = bought_at + INTERVAL '1 second'
    WHERE order_id = selected_order;
    BEGIN
        PERFORM customer_id FROM market.orders WHERE order_id = selected_order;
        RAISE EXCEPTION 'Оператор получил доступ к идентификатору клиента';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'ОК: идентификатор клиента скрыт от оператора (42501)';
    END;
    BEGIN
        DELETE FROM market.orders WHERE order_id = selected_order;
        RAISE EXCEPTION 'Оператор получил право удаления заказов';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'ОК: удаление заказа запрещено (42501)';
    END;
END $$;

SET LOCAL ROLE olist_admin;
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM control.audit_log WHERE operation = 'UPDATE' AND table_name = 'market.orders'
            AND active_role = 'olist_operator' AND old_data ? 'delivered_at' AND new_data ? 'delivered_at'
            AND old_data IS DISTINCT FROM new_data AND occurred_at >= transaction_timestamp()
    ) THEN
        RAISE EXCEPTION 'Не удалось найти запись аудита обновления';
    END IF;
    RAISE NOTICE 'ОК: UPDATE оператора сохранил роль, старый и новый JSON';
END $$;
REFRESH MATERIALIZED VIEW reporting.seller_risk_mart;

SET LOCAL ROLE olist_manager;
SELECT seller_id, reporting.seller_risk(seller_id)
FROM (SELECT seller_id FROM reporting.seller_health WHERE evaluated_count > 0 ORDER BY seller_id LIMIT 1) sample;
ROLLBACK;
