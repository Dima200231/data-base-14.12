CREATE INDEX orders_purchased_at_idx ON market.orders (purchased_at);
CREATE INDEX order_items_seller_idx ON market.order_items (seller_id, order_id);
CREATE INDEX geo_zip_idx ON market.geo_observations (zip_prefix);
CREATE INDEX payments_method_amount_idx ON market.payments (method, amount);
CREATE INDEX reviews_score_answered_idx ON market.reviews (score, answered_at);

