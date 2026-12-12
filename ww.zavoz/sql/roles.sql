-- Групповые роли. Повторно используются, если уже есть в этом кластере.
DO $$
DECLARE
    group_role text;
BEGIN
    FOREACH group_role IN ARRAY ARRAY['olist_analyst','olist_operator','olist_manager','olist_admin'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = group_role) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', group_role);
        END IF;
    END LOOP;
END;
$$;

REVOKE ALL ON SCHEMA market, reporting, control FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA market, reporting, control FROM PUBLIC;
GRANT USAGE ON SCHEMA reporting TO olist_analyst, olist_manager;
GRANT USAGE ON SCHEMA market TO olist_operator;
GRANT USAGE ON SCHEMA market, reporting, control TO olist_admin;

GRANT SELECT ON reporting.seller_risk_mart TO olist_analyst, olist_manager;
GRANT SELECT ON reporting.seller_health TO olist_manager;
GRANT EXECUTE ON FUNCTION reporting.risk_band(numeric), reporting.seller_risk(uuid) TO olist_manager;
GRANT SELECT (order_id, status, purchased_at, estimated_at, delivered_at) ON market.orders TO olist_operator;
GRANT UPDATE (delivered_at) ON market.orders TO olist_operator;
GRANT SELECT ON ALL TABLES IN SCHEMA market, reporting, control TO olist_admin;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA reporting TO olist_admin;
GRANT MAINTAIN ON reporting.seller_risk_mart TO olist_admin;
