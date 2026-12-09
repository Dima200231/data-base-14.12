CREATE FUNCTION market.validate_delivery() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    IF NEW.delivered_at < NEW.purchased_at THEN
        RAISE EXCEPTION 'Дата доставки заказа % раньше даты покупки', NEW.order_id
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER validate_delivery BEFORE INSERT OR UPDATE ON market.orders
FOR EACH ROW EXECUTE FUNCTION market.validate_delivery();

CREATE FUNCTION control.audit_change() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
    INSERT INTO control.audit_log (login_name, active_role, table_name, operation, old_data, new_data)
    VALUES (session_user, coalesce(nullif(current_setting('role', true), 'none'), session_user::text),
            TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME, TG_OP,
            CASE WHEN TG_OP IN ('UPDATE','DELETE') THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP IN ('INSERT','UPDATE') THEN to_jsonb(NEW) END);
    RETURN NULL;
END;
$$;

DO $$
DECLARE
    protected_table text;
BEGIN
    FOREACH protected_table IN ARRAY ARRAY['buyers','customers','orders','order_items','payments','reviews'] LOOP
        EXECUTE format('CREATE TRIGGER audit_rows AFTER INSERT OR UPDATE OR DELETE ON market.%I
                        FOR EACH ROW EXECUTE FUNCTION control.audit_change()', protected_table);
        EXECUTE format('CREATE TRIGGER audit_truncate AFTER TRUNCATE ON market.%I
                        FOR EACH STATEMENT EXECUTE FUNCTION control.audit_change()', protected_table);
    END LOOP;
END;
$$;

CREATE FUNCTION reporting.risk_band(bad_share numeric) RETURNS text
LANGUAGE plpgsql IMMUTABLE SET search_path = pg_catalog AS $$
BEGIN
    RETURN CASE WHEN bad_share IS NULL THEN 'NO_DATA'
                WHEN bad_share >= 0.20 THEN 'HIGH'
                WHEN bad_share >= 0.10 THEN 'MEDIUM'
                ELSE 'LOW' END;
END;
$$;
