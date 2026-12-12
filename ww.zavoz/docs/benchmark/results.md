PostgreSQL: PostgreSQL 17.7 on x86_64-windows, compiled by msvc-19.44.35219, 64-bit. Shared buffers: 128MB.

SHA-256 архива: `967e41e04fc306fe604e2a693f488995a8b41e5047418f8a5c8e4abd6deca784`.

| Запрос | Индекс | До, мс | После, мс | Shared hit/read до → после | Сканы до → после |
|---|---|---:|---:|---|---|
| 3 | `orders_purchased_at_idx` | 21.415 | 16.649 | 3308/0 → 3272/0 | Seq Scan (order_items), Seq Scan (orders), Seq Scan (products) → Seq Scan (order_items), Bitmap Heap Scan (orders), Bitmap Index Scan (orders_purchased_at_idx), Seq Scan (products) |
| 5 | `order_items_seller_idx` | 5.244 | 0.297 | 2106/0 → 741/0 | Seq Scan (order_items), Index Scan (orders) [orders_pkey] → Bitmap Heap Scan (order_items), Bitmap Index Scan (order_items_seller_idx), Index Scan (orders) [orders_pkey] |
| 6 | `geo_zip_idx` | 69.490 | 0.027 | 288/9355 → 14/0 | Seq Scan (geo_observations) → Index Scan (geo_observations) [geo_zip_idx] |
| 7 | `payments_method_amount_idx` | 22.169 | 14.679 | 3804/0 → 3165/0 | Seq Scan (payments), Seq Scan (orders), Index Scan (customers) [customers_pkey] → Bitmap Heap Scan (payments), Bitmap Index Scan (payments_method_amount_idx), Seq Scan (orders), Index Scan (customers) [customers_pkey] |
| 8 | `reviews_score_answered_idx` | 6.785 | 0.322 | 2009/0 → 761/0 | Seq Scan (reviews), Index Scan (orders) [orders_pkey] → Bitmap Heap Scan (reviews), Bitmap Index Scan (reviews_score_answered_idx), Index Scan (orders) [orders_pkey] |
