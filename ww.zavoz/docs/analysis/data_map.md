# Предметная область и карта данных

Olist объединяет продавцов и покупателей на нескольких бразильских маркетплейсах. В базе учитываются покупки с несколькими позициями, несколькими платежами и отзывами. По датам заказа можно сопоставить ожидаемую и фактическую доставку. Оператор ищет заказ и обновляет время получения. Аналитик сравнивает штаты и группы продавцов по объёму продаж и проблемным заказам. Менеджер разбирает работу конкретных продавцов, а администратор отвечает за права, контроль изменений и обслуживание. На основе базы можно определить, где задержки повторяются, в каких категориях выше продажи и какие заказы требуют проверки оплаты.

## Сущности и связи

| Таблица | Назначение | Первичный ключ и связи |
|---|---|---|
| buyers | Покупатель с устойчивым обезличенным идентификатором | buyer_id |
| customers | Профиль с адресными признаками для одного заказа | customer_id, FK buyer_id → buyers |
| orders | Покупка, статус и этапы доставки | order_id, UNIQUE FK customer_id → customers |
| order_items | Товарная позиция и её продавец | (order_id, item_no), FK orders, products, sellers |
| payments | Записи об оплате одного заказа | (order_id, payment_no), FK orders |
| reviews | Оценки с необязательным текстом | (review_id, order_id), FK orders |
| categories | Названия категорий и перевод | category_name |
| products | Категория и физические характеристики товара | product_id, необязательный FK category_name → categories |
| sellers | Местоположение продавца | seller_id |
| geo_observations | Исходные наблюдения координат по ZIP-префиксу | observation_id, ZIP-префикс не уникален |
| audit_log | История изменения защищённых таблиц | audit_id |
| import_runs | Публикации снимков и метрики качества | run_id |

Покупатель связан с несколькими профилями; профиль связан с максимум одним заказом. У заказа может быть несколько строк товара, платежей и отзывов. Товар и продавец имеют свои независимые справочники. Почтовый префикс не задаёт единственную точку и поэтому используется как аналитический признак и условие поиска. Для построения единственной точки на ZIP потребуется отдельное правило агрегирования.

## Карта данных

Примеры идентификаторов сокращены в таблице. «Да» в уникальности означает уникальность отдельного столбца. Столбцы с составным ключом указаны в примечании. Названия источников ниже сокращены, например «orders» означает `olist_orders_dataset.csv`. Точное соответствие заголовков проверяется загрузчиком.

| Источник | Сущность | Атрибут | Тип PostgreSQL | Пример | Обяз. | Уник. | Категория / связь |
|---|---|---|---|---|---|---|---|
| customers | buyers | buyer_id | uuid | 861e… | Да | Да | Потенциальные ПДн, PK |
| customers | customers | customer_id | uuid | 06b8… | Да | Да | Потенциальные ПДн, PK |
| customers | customers | buyer_id | uuid | 861e… | Да | Нет | Потенциальные ПДн, FK |
| customers | customers | zip_prefix | text | 14409 | Да | Нет | Потенциальные ПДн |
| customers | customers | city | text | franca | Да | Нет | Потенциальные ПДн |
| customers | customers | state | text | SP | Да | Нет | Потенциальные ПДн в профиле |
| translation, products | categories | category_name | text | perfumaria | Да | Да | Открытые, PK |
| translation | categories | english_name | text | perfumery | Нет | Нет | Открытые |
| products | products | product_id | uuid | 1e9e… | Да | Да | Открытые, PK |
| products | products | category_name | text | perfumaria | Нет | Нет | Открытые, FK |
| products | products | name_length | integer | 40 | Нет | Нет | Открытые |
| products | products | description_length | integer | 287 | Нет | Нет | Открытые |
| products | products | photos | integer | 1 | Нет | Нет | Открытые |
| products | products | weight_g | numeric | 225 | Нет | Нет | Открытые |
| products | products | length_cm | numeric | 16 | Нет | Нет | Открытые |
| products | products | height_cm | numeric | 10 | Нет | Нет | Открытые |
| products | products | width_cm | numeric | 4 | Нет | Нет | Открытые |
| sellers | sellers | seller_id | uuid | 3442… | Да | Да | Открытые, PK |
| sellers | sellers | zip_prefix | text | 13023 | Да | Нет | Открытые |
| sellers | sellers | city | text | campinas | Да | Нет | Открытые |
| sellers | sellers | state | text | SP | Да | Нет | Открытые |
| БД | geo_observations | observation_id | bigint identity | 1 | Да | Да | Открытые, PK |
| geolocation | geo_observations | zip_prefix | text | 01037 | Да | Нет | Открытые, точный поиск |
| geolocation | geo_observations | latitude | double precision | -23.5456 | Да | Нет | Открытые |
| geolocation | geo_observations | longitude | double precision | -46.6393 | Да | Нет | Открытые |
| geolocation | geo_observations | city | text | sao paulo | Да | Нет | Открытые |
| geolocation | geo_observations | state | text | SP | Да | Нет | Открытые |
| orders | orders | order_id | uuid | e481… | Да | Да | Внутренние, PK |
| orders | orders | customer_id | uuid | 9ef4… | Да | Да | Потенциальные ПДн, FK |
| orders | orders | status | text | delivered | Да | Нет | Внутренние, CHECK |
| orders | orders | purchased_at | timestamp | 2017-10-02 10:56:33 | Да | Нет | Внутренние |
| orders | orders | approved_at | timestamp | 2017-10-02 11:07:15 | Нет | Нет | Внутренние |
| orders | orders | handed_to_carrier_at | timestamp | 2017-10-04 19:55:00 | Нет | Нет | Внутренние |
| orders | orders | delivered_at | timestamp | 2017-10-10 21:25:13 | Нет | Нет | Внутренние |
| orders | orders | estimated_at | timestamp | 2017-10-18 00:00:00 | Да | Нет | Внутренние |
| order_items | order_items | order_id | uuid | 0001… | Да | Нет | Внутренние, FK, часть PK |
| order_items | order_items | item_no | integer | 1 | Да | Нет | Внутренние, часть PK |
| order_items | order_items | product_id | uuid | 4244… | Да | Нет | Внутренние, FK |
| order_items | order_items | seller_id | uuid | 4843… | Да | Нет | Внутренние, FK |
| order_items | order_items | shipping_limit_at | timestamp | 2017-09-19 09:45:35 | Да | Нет | Внутренние |
| order_items | order_items | price | numeric(12,2) | 58.90 | Да | Нет | Внутренние, BRL |
| order_items | order_items | freight | numeric(12,2) | 13.29 | Да | Нет | Внутренние, BRL |
| order_payments | payments | order_id | uuid | b81e… | Да | Нет | Внутренние, FK, часть PK |
| order_payments | payments | payment_no | integer | 1 | Да | Нет | Внутренние, часть PK |
| order_payments | payments | method | text | credit_card | Да | Нет | Внутренние, CHECK |
| order_payments | payments | installments | integer | 8 | Да | Нет | Внутренние |
| order_payments | payments | amount | numeric(12,2) | 99.33 | Да | Нет | Внутренние, BRL |
| order_reviews | reviews | review_id | uuid | 7bc2… | Да | Нет | Внутренние, часть PK |
| order_reviews | reviews | order_id | uuid | 73fc… | Да | Нет | Внутренние, FK, часть PK |
| order_reviews | reviews | score | smallint | 4 | Да | Нет | Внутренние, CHECK 1–5 |
| order_reviews | reviews | comment_title | text | NULL | Нет | Нет | Возможны ПДн |
| order_reviews | reviews | comment_message | text | NULL | Нет | Нет | Возможны ПДн |
| order_reviews | reviews | created_at | timestamp | 2018-01-18 00:00:00 | Да | Нет | Внутренние |
| order_reviews | reviews | answered_at | timestamp | 2018-01-18 21:46:59 | Да | Нет | Внутренние |
| БД | audit_log | audit_id | bigint identity | 1 | Да | Да | Внутренние, PK |
| БД | audit_log | occurred_at | timestamptz | 2026-12-06 18:00+03 | Да | Нет | Внутренние |
| БД | audit_log | login_name | name | etl_user | Да | Нет | Идентификатор сотрудника |
| БД | audit_log | active_role | text | olist_operator | Да | Нет | Внутренние |
| БД | audit_log | table_name | text | market.orders | Да | Нет | Внутренние |
| БД | audit_log | operation | text | UPDATE | Да | Нет | Внутренние |
| БД | audit_log | old_data | jsonb | {} | Нет | Нет | Следует классу исходной записи |
| БД | audit_log | new_data | jsonb | {} | Нет | Нет | Следует классу исходной записи |
| Загрузчик | import_runs | run_id | bigint identity | 1 | Да | Да | Внутренние, PK |
| Загрузчик | import_runs | archive_sha256 | text | 64 шестнадцатеричных знака | Да | Нет | Внутренние |
| БД | import_runs | loaded_at | timestamptz | 2026-12-06 18:00+03 | Да | Нет | Внутренние |
| Загрузчик | import_runs | quality | jsonb | {"rows": 71} | Да | Нет | Внутренние |

Тип UUID отражает 32 шестнадцатеричных символа в выгрузке. PostgreSQL показывает их с дефисами. Денежные значения хранятся десятичными числами. Почтовый префикс хранится текстом, чтобы сохранить ведущие нули. Операционные времена перенесены как локальные timestamp без заданного источником UTC-смещения. Контрольные события используют timestamptz.

Девять CSV дают 1 550 922 записи. В отзывах у 814 строк уже встречался тот же `review_id`, но составной ключ уникален. Географические совпадения сохраняются как наблюдения исходного файла. Категории без английского перевода добавляются с NULL. Пропуски дат этапов заказа и текстов отзывов остаются NULL. Диапазон покупок с 4 сентября 2016 по 17 октября 2018. [Карточка источника Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce).

