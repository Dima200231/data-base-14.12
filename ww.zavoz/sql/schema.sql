CREATE SCHEMA market;
CREATE SCHEMA reporting;
CREATE SCHEMA control;

CREATE TABLE market.buyers (
    buyer_id uuid PRIMARY KEY
);

CREATE TABLE market.customers (
    customer_id uuid PRIMARY KEY,
    buyer_id uuid NOT NULL REFERENCES market.buyers,
    zip_prefix text NOT NULL CHECK (zip_prefix ~ '^[0-9]{5}$'),
    city text NOT NULL,
    state text NOT NULL CHECK (state ~ '^[A-Z]{2}$')
);

CREATE TABLE market.categories (
    category_name text PRIMARY KEY,
    english_name text
);

CREATE TABLE market.products (
    product_id uuid PRIMARY KEY,
    category_name text REFERENCES market.categories,
    name_length integer CHECK (name_length >= 0),
    description_length integer CHECK (description_length >= 0),
    photos integer CHECK (photos >= 0),
    weight_g numeric CHECK (weight_g >= 0),
    length_cm numeric CHECK (length_cm >= 0),
    height_cm numeric CHECK (height_cm >= 0),
    width_cm numeric CHECK (width_cm >= 0)
);

CREATE TABLE market.sellers (
    seller_id uuid PRIMARY KEY,
    zip_prefix text NOT NULL CHECK (zip_prefix ~ '^[0-9]{5}$'),
    city text NOT NULL,
    state text NOT NULL CHECK (state ~ '^[A-Z]{2}$')
);

CREATE TABLE market.geo_observations (
    observation_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    zip_prefix text NOT NULL CHECK (zip_prefix ~ '^[0-9]{5}$'),
    latitude double precision NOT NULL CHECK (latitude BETWEEN -90 AND 90),
    longitude double precision NOT NULL CHECK (longitude BETWEEN -180 AND 180),
    city text NOT NULL,
    state text NOT NULL CHECK (state ~ '^[A-Z]{2}$')
);

CREATE TABLE market.orders (
    order_id uuid PRIMARY KEY,
    customer_id uuid NOT NULL UNIQUE REFERENCES market.customers,
    status text NOT NULL CHECK (status IN
        ('approved','canceled','created','delivered','invoiced','processing','shipped','unavailable')),
    purchased_at timestamp NOT NULL,
    approved_at timestamp,
    handed_to_carrier_at timestamp,
    delivered_at timestamp,
    estimated_at timestamp NOT NULL
);

CREATE TABLE market.order_items (
    order_id uuid REFERENCES market.orders,
    item_no integer CHECK (item_no > 0),
    product_id uuid NOT NULL REFERENCES market.products,
    seller_id uuid NOT NULL REFERENCES market.sellers,
    shipping_limit_at timestamp NOT NULL,
    price numeric(12,2) NOT NULL CHECK (price >= 0),
    freight numeric(12,2) NOT NULL CHECK (freight >= 0),
    PRIMARY KEY (order_id, item_no)
);

CREATE TABLE market.payments (
    order_id uuid REFERENCES market.orders,
    payment_no integer CHECK (payment_no > 0),
    method text NOT NULL CHECK (method IN ('credit_card','boleto','voucher','debit_card','not_defined')),
    installments integer NOT NULL CHECK (installments >= 0),
    amount numeric(12,2) NOT NULL CHECK (amount >= 0),
    PRIMARY KEY (order_id, payment_no)
);

CREATE TABLE market.reviews (
    review_id uuid,
    order_id uuid REFERENCES market.orders,
    score smallint NOT NULL CHECK (score BETWEEN 1 AND 5),
    comment_title text,
    comment_message text,
    created_at timestamp NOT NULL,
    answered_at timestamp NOT NULL,
    PRIMARY KEY (review_id, order_id)
);

CREATE TABLE control.audit_log (
    audit_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    login_name name NOT NULL,
    active_role text NOT NULL,
    table_name text NOT NULL,
    operation text NOT NULL CHECK (operation IN ('INSERT','UPDATE','DELETE','TRUNCATE')),
    old_data jsonb,
    new_data jsonb
);

CREATE TABLE control.import_runs (
    run_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    archive_sha256 text NOT NULL CHECK (archive_sha256 ~ '^[a-f0-9]{64}$'),
    loaded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    quality jsonb NOT NULL
);

