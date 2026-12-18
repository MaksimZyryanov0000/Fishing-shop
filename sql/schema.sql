-- =====================================================================
-- Рыболовный магазин: структура базы данных fishing_shop (PostgreSQL 14+)
-- Домены, таблицы, функции, триггеры и представления.
-- Выполняется внутри уже созданной пустой базы.
-- =====================================================================
SET client_encoding TO 'UTF8';

-- Нужно для ограничений EXCLUDE: «равенство номера + пересечение периодов».
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- ========================== 1. ДОМЕНЫ ================================

CREATE DOMAIN phone_ru AS varchar(16)
    CONSTRAINT phone_ru_format
    CHECK (VALUE ~ '^\+7 [0-9]{3} [0-9]{3}-[0-9]{2}-[0-9]{2}$');

CREATE DOMAIN inn_code AS varchar(12)
    CONSTRAINT inn_code_format
    CHECK (VALUE ~ '^([0-9]{10}|[0-9]{12})$');

CREATE DOMAIN person_name AS varchar(60)
    CONSTRAINT person_name_filled CHECK (btrim(VALUE) <> '');

CREATE DOMAIN title_text AS varchar(150)
    CONSTRAINT title_text_filled CHECK (btrim(VALUE) <> '');

CREATE DOMAIN address_text AS varchar(200)
    CONSTRAINT address_text_filled CHECK (btrim(VALUE) <> '');

CREATE DOMAIN doc_number AS varchar(30)
    CONSTRAINT doc_number_filled CHECK (btrim(VALUE) <> '');

CREATE DOMAIN birthday AS date
    CONSTRAINT birthday_real
    CHECK (VALUE > DATE '1900-01-01' AND VALUE <= CURRENT_DATE);

CREATE DOMAIN money_amount AS numeric(12,2)
    CONSTRAINT money_amount_positive CHECK (VALUE > 0);

CREATE DOMAIN item_quantity AS numeric(10,3)
    CONSTRAINT item_quantity_positive CHECK (VALUE > 0);

CREATE DOMAIN stock_quantity AS numeric(10,3)
    CONSTRAINT stock_quantity_not_negative CHECK (VALUE >= 0);

CREATE DOMAIN percent_value AS numeric(5,2)
    CONSTRAINT percent_value_range CHECK (VALUE >= 0 AND VALUE <= 100);

CREATE DOMAIN vat_value AS smallint
    CONSTRAINT vat_value_known CHECK (VALUE IN (0, 5, 7, 10, 22));

-- ========================== 2. ТАБЛИЦЫ ===============================

CREATE TABLE stores (
    id       integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name     title_text   NOT NULL,
    address  address_text NOT NULL,
    inn      inn_code     NOT NULL,
    CONSTRAINT stores_address_unique UNIQUE (address)
);

CREATE TABLE cash_registers (
    id          integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    store_id    integer     NOT NULL,
    zone        varchar(60) NOT NULL,
    kkt_number  varchar(20) NOT NULL,
    CONSTRAINT cash_registers_store_fk
        FOREIGN KEY (store_id) REFERENCES stores (id) ON DELETE RESTRICT,
    CONSTRAINT cash_registers_kkt_unique  UNIQUE (kkt_number),
    CONSTRAINT cash_registers_zone_unique UNIQUE (store_id, zone),
    CONSTRAINT cash_registers_zone_filled CHECK (btrim(zone) <> ''),
    CONSTRAINT cash_registers_kkt_format  CHECK (kkt_number ~ '^[0-9]{10,20}$')
);

CREATE TABLE employees (
    id           integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    last_name    person_name NOT NULL,
    first_name   person_name NOT NULL,
    middle_name  person_name,
    job_title    varchar(40) NOT NULL,
    birth_date   birthday    NOT NULL,
    phone        phone_ru    NOT NULL,
    passport     varchar(11) NOT NULL,
    hired_on     date        NOT NULL DEFAULT CURRENT_DATE,
    CONSTRAINT employees_phone_unique    UNIQUE (phone),
    CONSTRAINT employees_passport_unique UNIQUE (passport),
    CONSTRAINT employees_passport_format CHECK (passport ~ '^[0-9]{4} [0-9]{6}$'),
    CONSTRAINT employees_known_job CHECK (job_title IN
        ('Системный администратор', 'Продавец-кассир',
         'Менеджер по закупкам', 'Директор')),
    CONSTRAINT employees_adult CHECK (hired_on >= birth_date + INTERVAL '18 years')
);

CREATE TABLE shifts (
    id                integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id       integer      NOT NULL,
    cash_register_id  integer      NOT NULL,
    opened_at         timestamp(0) NOT NULL DEFAULT LOCALTIMESTAMP(0),
    closed_at         timestamp(0),
    CONSTRAINT shifts_employee_fk
        FOREIGN KEY (employee_id) REFERENCES employees (id) ON DELETE RESTRICT,
    CONSTRAINT shifts_register_fk
        FOREIGN KEY (cash_register_id) REFERENCES cash_registers (id) ON DELETE RESTRICT,
    CONSTRAINT shifts_length CHECK (closed_at IS NULL
        OR (closed_at > opened_at AND closed_at <= opened_at + INTERVAL '24 hours')),
    -- один сотрудник не может одновременно стоять на двух кассах
    CONSTRAINT shifts_employee_busy EXCLUDE USING gist (
        employee_id WITH =,
        tsrange(opened_at, COALESCE(closed_at, opened_at + INTERVAL '24 hours')) WITH &&),
    -- и одну кассу не занимают два сотрудника сразу
    CONSTRAINT shifts_register_busy EXCLUDE USING gist (
        cash_register_id WITH =,
        tsrange(opened_at, COALESCE(closed_at, opened_at + INTERVAL '24 hours')) WITH &&)
);

CREATE TABLE loyalty_levels (
    id                integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name              title_text    NOT NULL,
    min_total         numeric(12,2) NOT NULL,
    discount_percent  percent_value NOT NULL,
    CONSTRAINT loyalty_levels_name_unique  UNIQUE (name),
    CONSTRAINT loyalty_levels_total_unique UNIQUE (min_total),
    CONSTRAINT loyalty_levels_total_not_negative CHECK (min_total >= 0)
);

CREATE TABLE clients (
    id             integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    last_name      person_name  NOT NULL,
    first_name     person_name  NOT NULL,
    middle_name    person_name,
    gender         char(1)      NOT NULL,
    birth_date     birthday,
    phone          phone_ru     NOT NULL,
    email          varchar(120),
    registered_on  date         NOT NULL DEFAULT CURRENT_DATE,
    CONSTRAINT clients_phone_unique UNIQUE (phone),
    CONSTRAINT clients_email_unique UNIQUE (email),
    CONSTRAINT clients_known_gender CHECK (gender IN ('м', 'ж')),
    CONSTRAINT clients_email_format
        CHECK (email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')
);

-- Дисконтная карта: программа лояльности. Карта привязана к клиенту, а значит и к его
-- уникальному телефону. Уровень («статус») и скидка карты не хранятся: они вычисляются
-- по накопленной сумме покупок (функция card_discount, представление card_balances).
CREATE TABLE discount_cards (
    id           integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    card_number  varchar(20) NOT NULL,
    client_id    integer     NOT NULL,
    issued_on    date        NOT NULL DEFAULT CURRENT_DATE,
    status       varchar(15) NOT NULL DEFAULT 'Активна',
    CONSTRAINT discount_cards_client_fk
        FOREIGN KEY (client_id) REFERENCES clients (id) ON DELETE RESTRICT,
    CONSTRAINT discount_cards_number_unique UNIQUE (card_number),
    CONSTRAINT discount_cards_number_format CHECK (card_number ~ '^[0-9]{6,20}$'),
    CONSTRAINT discount_cards_known_status  CHECK (status IN ('Активна', 'Заблокирована'))
);

-- у клиента может быть много карт (утерянную блокируют), но действующая — одна
CREATE UNIQUE INDEX discount_cards_one_active
    ON discount_cards (client_id) WHERE status = 'Активна';

CREATE TABLE categories (
    id                 integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name               title_text  NOT NULL,
    section_code       varchar(10) NOT NULL,
    description        text,
    discounts_allowed  boolean     NOT NULL DEFAULT true,
    CONSTRAINT categories_name_unique    UNIQUE (name),
    CONSTRAINT categories_section_unique UNIQUE (section_code),
    CONSTRAINT categories_section_filled CHECK (btrim(section_code) <> '')
);

CREATE TABLE products (
    id           integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    article      varchar(30)    NOT NULL,
    barcode      varchar(14)    NOT NULL,
    name         title_text     NOT NULL,
    category_id  integer        NOT NULL,
    brand        varchar(60)    NOT NULL,
    unit         varchar(4)     NOT NULL DEFAULT 'шт',
    length_m     numeric(5,2),
    test_min_g   numeric(6,1),
    test_max_g   numeric(6,1),
    material     varchar(60),
    weight_g     numeric(8,1),
    description  text,
    base_price   money_amount   NOT NULL,
    vat_rate     vat_value      NOT NULL DEFAULT 22,
    stock_qty    stock_quantity NOT NULL DEFAULT 0,
    min_stock    stock_quantity NOT NULL DEFAULT 0,
    CONSTRAINT products_category_fk
        FOREIGN KEY (category_id) REFERENCES categories (id) ON DELETE RESTRICT,
    CONSTRAINT products_article_unique UNIQUE (article),
    CONSTRAINT products_barcode_unique UNIQUE (barcode),
    CONSTRAINT products_article_filled CHECK (btrim(article) <> ''),
    CONSTRAINT products_brand_filled   CHECK (btrim(brand) <> ''),
    CONSTRAINT products_barcode_format CHECK (barcode ~ '^[0-9]{8,14}$'),
    CONSTRAINT products_known_unit     CHECK (unit IN ('шт', 'кг', 'упак')),
    CONSTRAINT products_length_positive CHECK (length_m > 0),
    CONSTRAINT products_weight_positive CHECK (weight_g > 0),
    CONSTRAINT products_description_filled CHECK (btrim(description) <> ''),
    CONSTRAINT products_test_range CHECK (
        (test_min_g IS NULL) = (test_max_g IS NULL)
        AND test_min_g >= 0 AND test_max_g >= test_min_g),
    CONSTRAINT products_whole_pieces CHECK (
        unit = 'кг' OR (stock_qty = trunc(stock_qty) AND min_stock = trunc(min_stock)))
);

CREATE TABLE promotions (
    id                integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name              title_text    NOT NULL,
    category_id       integer       NOT NULL,
    discount_percent  percent_value NOT NULL,
    starts_on         date          NOT NULL,
    ends_on           date          NOT NULL,
    CONSTRAINT promotions_category_fk
        FOREIGN KEY (category_id) REFERENCES categories (id) ON DELETE RESTRICT,
    CONSTRAINT promotions_not_zero CHECK (discount_percent > 0),
    CONSTRAINT promotions_dates    CHECK (ends_on >= starts_on),
    -- на одну категорию в один день действует не больше одной акции
    CONSTRAINT promotions_no_overlap EXCLUDE USING gist (
        category_id WITH =, daterange(starts_on, ends_on, '[]') WITH &&)
);

CREATE TABLE suppliers (
    id               integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name             title_text   NOT NULL,
    inn              inn_code     NOT NULL,
    kpp              varchar(9),
    legal_address    address_text NOT NULL,
    contact_person   varchar(120) NOT NULL,
    phone            phone_ru     NOT NULL,
    CONSTRAINT suppliers_inn_unique      UNIQUE (inn),
    CONSTRAINT suppliers_contact_filled  CHECK (btrim(contact_person) <> ''),
    CONSTRAINT suppliers_kpp_format      CHECK (kpp ~ '^[0-9]{9}$'),
    -- у организации (ИНН из 10 цифр) КПП обязателен, у ИП (12 цифр) его нет
    CONSTRAINT suppliers_kpp_required    CHECK (length(inn) = 12 OR kpp IS NOT NULL)
);

-- Договоры поставки. У одного поставщика их может быть много (старые не стираются),
-- но в каждый день действует не больше одного.
CREATE TABLE contracts (
    id           integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_id  integer    NOT NULL,
    number       doc_number NOT NULL,
    signed_on    date       NOT NULL DEFAULT CURRENT_DATE,
    valid_until  date,                       -- пусто — договор бессрочный
    CONSTRAINT contracts_supplier_fk
        FOREIGN KEY (supplier_id) REFERENCES suppliers (id) ON DELETE RESTRICT,
    CONSTRAINT contracts_number_unique UNIQUE (supplier_id, number),
    CONSTRAINT contracts_period CHECK (valid_until IS NULL OR valid_until >= signed_on),
    CONSTRAINT contracts_no_overlap EXCLUDE USING gist (
        supplier_id WITH =, daterange(signed_on, valid_until, '[]') WITH &&)
);

-- Поставка идёт по договору (поставщик определяется договором) и оформляется
-- сотрудником — менеджером по закупкам (кладовщиком).
CREATE TABLE supplies (
    id              integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    contract_id     integer     NOT NULL,
    employee_id     integer     NOT NULL,
    invoice_number  doc_number  NOT NULL,
    received_on     date        NOT NULL DEFAULT CURRENT_DATE,
    status          varchar(15) NOT NULL DEFAULT 'В пути',
    CONSTRAINT supplies_contract_fk
        FOREIGN KEY (contract_id) REFERENCES contracts (id) ON DELETE RESTRICT,
    CONSTRAINT supplies_employee_fk
        FOREIGN KEY (employee_id) REFERENCES employees (id) ON DELETE RESTRICT,
    CONSTRAINT supplies_invoice_unique UNIQUE (contract_id, invoice_number),
    CONSTRAINT supplies_known_status   CHECK (status IN ('В пути', 'Принято', 'Расхождения'))
);

CREATE TABLE supply_items (
    id              integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supply_id       integer       NOT NULL,
    product_id      integer       NOT NULL,
    quantity        item_quantity NOT NULL,
    purchase_price  money_amount  NOT NULL,
    CONSTRAINT supply_items_supply_fk
        FOREIGN KEY (supply_id) REFERENCES supplies (id) ON DELETE CASCADE,
    CONSTRAINT supply_items_product_fk
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE RESTRICT,
    CONSTRAINT supply_items_product_once UNIQUE (supply_id, product_id)
);

-- Оплаты поставщикам: каждая оплата относится к одной поставке (накладной).
-- Взаиморасчёты (сколько поставлено, оплачено и осталось заплатить) считаются
-- по поставкам и оплатам в представлениях supply_settlements и contract_settlements.
CREATE TABLE supplier_payments (
    id              integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supply_id       integer      NOT NULL,
    payment_number  doc_number   NOT NULL,
    paid_on         date         NOT NULL DEFAULT CURRENT_DATE,
    amount          money_amount NOT NULL,
    method          varchar(12)  NOT NULL DEFAULT 'безналичные',
    CONSTRAINT supplier_payments_supply_fk
        FOREIGN KEY (supply_id) REFERENCES supplies (id) ON DELETE RESTRICT,
    CONSTRAINT supplier_payments_number_unique UNIQUE (payment_number),
    CONSTRAINT supplier_payments_known_method  CHECK (method IN ('безналичные', 'наличные')),
    CONSTRAINT supplier_payments_not_future    CHECK (paid_on <= CURRENT_DATE)
);

CREATE TABLE orders (
    id                 integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    receipt_number     doc_number   NOT NULL,
    created_at         timestamp(0) NOT NULL DEFAULT LOCALTIMESTAMP(0),
    shift_id           integer      NOT NULL,
    client_id          integer,
    channel            varchar(10)  NOT NULL DEFAULT 'касса',
    kind               varchar(10)  NOT NULL DEFAULT 'продажа',
    original_order_id  integer,
    payment_type       varchar(10),
    is_preorder        boolean      NOT NULL DEFAULT false,
    status             varchar(15)  NOT NULL DEFAULT 'Новый',
    CONSTRAINT orders_shift_fk
        FOREIGN KEY (shift_id) REFERENCES shifts (id) ON DELETE RESTRICT,
    CONSTRAINT orders_client_fk
        FOREIGN KEY (client_id) REFERENCES clients (id) ON DELETE RESTRICT,
    CONSTRAINT orders_original_fk
        FOREIGN KEY (original_order_id) REFERENCES orders (id) ON DELETE RESTRICT,
    CONSTRAINT orders_number_unique  UNIQUE (receipt_number),
    CONSTRAINT orders_known_channel  CHECK (channel IN ('касса', 'интернет')),
    CONSTRAINT orders_known_kind     CHECK (kind IN ('продажа', 'возврат')),
    CONSTRAINT orders_known_payment  CHECK (payment_type IN ('наличные', 'карта', 'онлайн')),
    CONSTRAINT orders_known_status   CHECK (status IN
        ('Новый', 'Оплачен', 'Собирается', 'Готов к выдаче', 'Выдан', 'Отменён')),
    CONSTRAINT orders_payment_required CHECK
        (status IN ('Новый', 'Отменён') OR payment_type IS NOT NULL),
    CONSTRAINT orders_return_link CHECK
        ((kind = 'возврат') = (original_order_id IS NOT NULL)),
    CONSTRAINT orders_preorder_online CHECK
        (NOT is_preorder OR (channel = 'интернет' AND kind = 'продажа'))
);

CREATE TABLE order_items (
    id                integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id          integer       NOT NULL,
    product_id        integer       NOT NULL,
    quantity          item_quantity NOT NULL,
    unit_price        money_amount  NOT NULL,  -- цена на момент продажи
    discount_percent  percent_value NOT NULL,  -- скидка на момент продажи
    vat_rate          vat_value     NOT NULL,  -- ставка НДС на момент продажи
    CONSTRAINT order_items_order_fk
        FOREIGN KEY (order_id) REFERENCES orders (id) ON DELETE CASCADE,
    CONSTRAINT order_items_product_fk
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE RESTRICT,
    CONSTRAINT order_items_product_once UNIQUE (order_id, product_id)
);

CREATE TABLE stock_notifications (
    id            integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id    integer        NOT NULL,
    created_at    timestamp(0)   NOT NULL DEFAULT LOCALTIMESTAMP(0),
    stock_left    stock_quantity NOT NULL,
    is_processed  boolean        NOT NULL DEFAULT false,
    CONSTRAINT stock_notifications_product_fk
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
);

-- не больше одного необработанного уведомления на товар
CREATE UNIQUE INDEX stock_notifications_one_open
    ON stock_notifications (product_id) WHERE NOT is_processed;

-- индексы по внешним ключам, по которым чаще всего соединяют таблицы
CREATE INDEX products_category_idx     ON products (category_id);
CREATE INDEX orders_client_idx         ON orders (client_id);
CREATE INDEX orders_shift_idx          ON orders (shift_id);
CREATE INDEX order_items_product_idx   ON order_items (product_id);
CREATE INDEX supply_items_product_idx  ON supply_items (product_id);
CREATE INDEX supplies_contract_idx     ON supplies (contract_id);
CREATE INDEX supplier_payments_supply_idx ON supplier_payments (supply_id);
CREATE INDEX discount_cards_client_idx ON discount_cards (client_id);

-- =================== 3. ФУНКЦИИ ДЛЯ РАСЧЁТОВ =========================

-- Стоимость строки чека: количество × цена × (1 − скидка / 100)
CREATE FUNCTION line_total(p_quantity numeric, p_price numeric, p_discount numeric)
RETURNS numeric LANGUAGE sql IMMUTABLE AS $$
    SELECT round(p_quantity * p_price * (1 - p_discount / 100), 2);
$$;

-- Накопленная сумма покупок клиента: проведённые продажи минус возвраты.
-- Продажа на кассе засчитывается при оплате, интернет-заказ — когда его выдали.
-- Не хранится в таблице clients, а всегда вычисляется по чекам.
CREATE FUNCTION client_purchases(p_client integer)
RETURNS numeric LANGUAGE sql STABLE AS $$
    SELECT COALESCE(SUM(
               CASE WHEN o.kind = 'продажа' THEN 1 ELSE -1 END
               * line_total(i.quantity, i.unit_price, i.discount_percent)), 0)
      FROM orders o
      JOIN order_items i ON i.order_id = o.id
     WHERE o.client_id = p_client
       AND o.status NOT IN ('Новый', 'Отменён')
       AND (o.kind = 'возврат' OR o.channel = 'касса' OR o.status = 'Выдан');
$$;

-- Накопительная скидка по действующей дисконтной карте, %.
-- Нет карты или карта заблокирована — скидки нет.
CREATE FUNCTION card_discount(p_client integer)
RETURNS numeric LANGUAGE sql STABLE AS $$
    SELECT COALESCE((
        SELECT l.discount_percent
          FROM discount_cards d
          JOIN loyalty_levels l ON l.min_total <= client_purchases(d.client_id)
         WHERE d.client_id = p_client AND d.status = 'Активна'
         ORDER BY l.min_total DESC
         LIMIT 1), 0);
$$;

-- Итоговая скидка для строки: скидка по карте + скидка по акции.
CREATE FUNCTION calc_discount(p_order integer, p_product integer)
RETURNS numeric LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_client    integer;
    v_date      date;
    v_category  integer;
    v_allowed   boolean;
    v_card      numeric := 0;
    v_promo     numeric := 0;
BEGIN
    SELECT client_id, created_at::date INTO v_client, v_date
      FROM orders WHERE id = p_order;

    SELECT c.id, c.discounts_allowed INTO v_category, v_allowed
      FROM products p JOIN categories c ON c.id = p.category_id
     WHERE p.id = p_product;

    -- на «живую наживку» карта не действует (categories.discounts_allowed)
    IF v_allowed AND v_client IS NOT NULL THEN
        v_card := card_discount(v_client);
    END IF;

    SELECT COALESCE(MAX(discount_percent), 0) INTO v_promo
      FROM promotions
     WHERE category_id = v_category AND v_date BETWEEN starts_on AND ends_on;

    RETURN LEAST(v_card + v_promo, 100);
END;
$$;

-- ===================== 4. ТРИГГЕРЫ: ЧЕКИ =============================

-- Правила для «шапки» чека: статусы, запрет правки оплаченного, возвраты.
CREATE FUNCTION orders_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_source orders%ROWTYPE;
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.status NOT IN ('Новый', 'Отменён') THEN
            RAISE EXCEPTION 'Чек № % уже оплачен: удалить его нельзя. Возврат оформляется чеком возврата',
                OLD.receipt_number;
        END IF;
        RETURN OLD;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'Новый' THEN
            RAISE EXCEPTION 'Чек создаётся только в статусе «Новый»: сначала добавьте строки, потом проведите оплату';
        END IF;
    ELSE
        IF NEW.status = OLD.status THEN
            IF OLD.status <> 'Новый' AND NEW IS DISTINCT FROM OLD THEN
                RAISE EXCEPTION 'Чек № % в статусе «%» изменять нельзя', OLD.receipt_number, OLD.status;
            END IF;
        ELSE
            IF NOT ((OLD.status, NEW.status) IN (
                    ('Новый', 'Оплачен'),        ('Новый', 'Отменён'),
                    ('Оплачен', 'Собирается'),   ('Оплачен', 'Выдан'),
                    ('Собирается', 'Готов к выдаче'),
                    ('Готов к выдаче', 'Выдан'))) THEN
                RAISE EXCEPTION 'Переход статуса «%» → «%» запрещён', OLD.status, NEW.status;
            END IF;
            IF OLD.status <> 'Новый'
               AND (to_jsonb(NEW) - 'status') <> (to_jsonb(OLD) - 'status') THEN
                RAISE EXCEPTION 'После оплаты в чеке можно менять только статус';
            END IF;
            IF NEW.status = 'Оплачен'
               AND NOT EXISTS (SELECT 1 FROM order_items WHERE order_id = NEW.id) THEN
                RAISE EXCEPTION 'Нельзя оплатить пустой чек: добавьте хотя бы одну строку';
            END IF;
        END IF;

        IF (NEW.kind, NEW.original_order_id) IS DISTINCT FROM (OLD.kind, OLD.original_order_id)
           AND EXISTS (SELECT 1 FROM order_items WHERE order_id = NEW.id) THEN
            RAISE EXCEPTION 'Чтобы сменить вид чека или исходный чек, сначала удалите его строки';
        END IF;
    END IF;

    -- «зеркальный» чек возврата ссылается только на оплаченную продажу
    IF NEW.kind = 'возврат' AND NEW.original_order_id IS NOT NULL
       AND NEW.status = 'Новый' THEN
        SELECT * INTO v_source FROM orders WHERE id = NEW.original_order_id;
        IF FOUND THEN
            IF v_source.kind <> 'продажа' OR v_source.status IN ('Новый', 'Отменён') THEN
                RAISE EXCEPTION 'Возврат возможен только по оплаченному чеку продажи';
            END IF;
            IF v_source.channel = 'интернет' AND v_source.status <> 'Выдан' THEN
                RAISE EXCEPTION 'Интернет-заказ ещё не выдан покупателю: возвращать нечего';
            END IF;
            IF NEW.client_id IS NULL THEN
                NEW.client_id := v_source.client_id;
            ELSIF NEW.client_id IS DISTINCT FROM v_source.client_id THEN
                RAISE EXCEPTION 'Покупатель в чеке возврата должен совпадать с покупателем исходного чека';
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER orders_guard_trigger
    BEFORE INSERT OR UPDATE OR DELETE ON orders
    FOR EACH ROW EXECUTE FUNCTION orders_guard();

-- Списание товара по чеку с проверкой остатка.
CREATE PROCEDURE write_off_order(p_order integer)
LANGUAGE plpgsql AS $$
DECLARE
    r record;
BEGIN
    FOR r IN
        SELECT i.quantity, p.id AS product_id, p.name, p.stock_qty
          FROM order_items i JOIN products p ON p.id = i.product_id
         WHERE i.order_id = p_order
         ORDER BY p.id
           FOR UPDATE OF p
    LOOP
        IF r.stock_qty < r.quantity THEN
            RAISE EXCEPTION 'Недостаточно товара «%» на складе: в наличии %, нужно %',
                r.name, trim_scale(r.stock_qty), trim_scale(r.quantity);
        END IF;
        UPDATE products SET stock_qty = stock_qty - r.quantity WHERE id = r.product_id;
    END LOOP;
END;
$$;

-- Движение склада при смене статуса чека.
CREATE FUNCTION orders_move_stock()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.kind = 'возврат' THEN
        IF NEW.status = 'Оплачен' THEN          -- товар вернулся на склад
            UPDATE products p SET stock_qty = p.stock_qty + i.quantity
              FROM order_items i
             WHERE i.order_id = NEW.id AND p.id = i.product_id;
        END IF;
    ELSIF (NOT NEW.is_preorder AND NEW.status = 'Оплачен')
       OR (NEW.is_preorder AND NEW.status = 'Выдан') THEN
        CALL write_off_order(NEW.id);           -- предзаказ списывается при выдаче
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER orders_move_stock_trigger
    AFTER UPDATE ON orders
    FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
    EXECUTE FUNCTION orders_move_stock();

-- Правила для строк чека. Заодно подставляет цену, скидку и НДС.
CREATE FUNCTION order_items_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_order     orders%ROWTYPE;
    v_product   products%ROWTYPE;
    v_source    order_items%ROWTYPE;
    v_returned  numeric;
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        SELECT * INTO v_order FROM orders WHERE id = OLD.order_id;
        -- чек не найден только при каскадном удалении вместе с самим чеком
        IF FOUND AND v_order.status <> 'Новый' THEN
            RAISE EXCEPTION 'Чек № % в статусе «%»: его строки нельзя изменять и удалять',
                v_order.receipt_number, v_order.status;
        END IF;
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    SELECT * INTO v_order FROM orders WHERE id = NEW.order_id;
    IF NOT FOUND THEN
        RETURN NEW;                 -- ошибку выдаст внешний ключ или NOT NULL
    END IF;
    IF v_order.status <> 'Новый' THEN
        RAISE EXCEPTION 'Чек № % в статусе «%»: добавлять в него строки нельзя',
            v_order.receipt_number, v_order.status;
    END IF;

    SELECT * INTO v_product FROM products WHERE id = NEW.product_id;
    IF NOT FOUND THEN
        RETURN NEW;
    END IF;
    IF v_product.unit <> 'кг' AND NEW.quantity <> trunc(NEW.quantity) THEN
        RAISE EXCEPTION 'Товар «%» продаётся поштучно: количество должно быть целым', v_product.name;
    END IF;

    -- если в строке заменили товар, старые цену и скидку не переносим
    IF TG_OP = 'UPDATE' THEN
        IF NEW.product_id IS DISTINCT FROM OLD.product_id THEN
            IF NEW.unit_price = OLD.unit_price THEN NEW.unit_price := NULL; END IF;
            IF NEW.discount_percent = OLD.discount_percent THEN NEW.discount_percent := NULL; END IF;
            IF NEW.vat_rate = OLD.vat_rate THEN NEW.vat_rate := NULL; END IF;
        END IF;
    END IF;

    IF v_order.kind = 'возврат' THEN
        SELECT * INTO v_source FROM order_items
         WHERE order_id = v_order.original_order_id AND product_id = NEW.product_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Товара «%» нет в исходном чеке: вернуть его нельзя', v_product.name;
        END IF;
        SELECT COALESCE(SUM(i.quantity), 0) INTO v_returned
          FROM order_items i JOIN orders o ON o.id = i.order_id
         WHERE o.original_order_id = v_order.original_order_id
           AND o.status <> 'Отменён'
           AND i.product_id = NEW.product_id
           AND i.id IS DISTINCT FROM NEW.id;
        IF NEW.quantity > v_source.quantity - v_returned THEN
            RAISE EXCEPTION 'Нельзя вернуть больше, чем продано: по товару «%» к возврату доступно %',
                v_product.name, trim_scale(v_source.quantity - v_returned);
        END IF;
        -- возврат всегда по той цене, по которой продали
        NEW.unit_price       := v_source.unit_price;
        NEW.discount_percent := v_source.discount_percent;
        NEW.vat_rate         := v_source.vat_rate;
    ELSE
        IF NOT v_order.is_preorder AND NEW.quantity > v_product.stock_qty THEN
            RAISE EXCEPTION 'Недостаточно товара «%» на складе: в наличии %, запрошено %',
                v_product.name, trim_scale(v_product.stock_qty), trim_scale(NEW.quantity);
        END IF;
        NEW.unit_price       := COALESCE(NEW.unit_price, v_product.base_price);
        NEW.discount_percent := COALESCE(NEW.discount_percent,
                                         calc_discount(NEW.order_id, NEW.product_id));
        NEW.vat_rate         := COALESCE(NEW.vat_rate, v_product.vat_rate);
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER order_items_guard_trigger
    BEFORE INSERT OR UPDATE OR DELETE ON order_items
    FOR EACH ROW EXECUTE FUNCTION order_items_guard();

-- ==================== 5. ТРИГГЕРЫ: ПОСТАВКИ ==========================

CREATE FUNCTION supplies_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_contract contracts%ROWTYPE;
    v_employee employees%ROWTYPE;
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.status = 'Принято' THEN
            RAISE EXCEPTION 'Поставка № % уже принята на склад: удалить её нельзя', OLD.invoice_number;
        END IF;
        RETURN OLD;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'В пути' THEN
            RAISE EXCEPTION 'Поставка создаётся в статусе «В пути»: сначала добавьте строки, потом примите её';
        END IF;
    ELSE
        IF OLD.status = 'Принято' AND NEW IS DISTINCT FROM OLD THEN
            RAISE EXCEPTION 'Поставка № % уже принята на склад: изменять её нельзя', OLD.invoice_number;
        END IF;
        IF NEW.status <> OLD.status AND NEW.status = 'В пути' THEN
            RAISE EXCEPTION 'Переход статуса «%» → «%» запрещён', OLD.status, NEW.status;
        END IF;
        IF NEW.status = 'Принято' AND OLD.status <> 'Принято'
           AND NOT EXISTS (SELECT 1 FROM supply_items WHERE supply_id = NEW.id) THEN
            RAISE EXCEPTION 'Нельзя принять пустую поставку: добавьте хотя бы одну строку';
        END IF;
    END IF;

    -- договор должен действовать на дату поступления, а поставку оформляет кладовщик
    IF TG_OP = 'INSERT'
       OR (NEW.contract_id, NEW.received_on, NEW.employee_id)
          IS DISTINCT FROM (OLD.contract_id, OLD.received_on, OLD.employee_id) THEN
        SELECT * INTO v_contract FROM contracts WHERE id = NEW.contract_id;
        IF FOUND AND (NEW.received_on < v_contract.signed_on
                      OR NEW.received_on > COALESCE(v_contract.valid_until, 'infinity'::date)) THEN
            RAISE EXCEPTION 'Дата поступления % вне срока действия договора № % (с % по %)',
                to_char(NEW.received_on, 'DD.MM.YYYY'), v_contract.number,
                to_char(v_contract.signed_on, 'DD.MM.YYYY'),
                COALESCE(to_char(v_contract.valid_until, 'DD.MM.YYYY'), 'бессрочно');
        END IF;
        SELECT * INTO v_employee FROM employees WHERE id = NEW.employee_id;
        IF FOUND AND v_employee.job_title <> 'Менеджер по закупкам' THEN
            RAISE EXCEPTION 'Поставку оформляет менеджер по закупкам (кладовщик), а не «%»: %',
                v_employee.job_title, concat_ws(' ', v_employee.last_name, v_employee.first_name);
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER supplies_guard_trigger
    BEFORE INSERT OR UPDATE OR DELETE ON supplies
    FOR EACH ROW EXECUTE FUNCTION supplies_guard();

-- Приход товара на склад после приёмки поставки.
CREATE FUNCTION supplies_receive()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    UPDATE products p SET stock_qty = p.stock_qty + i.quantity
      FROM supply_items i
     WHERE i.supply_id = NEW.id AND p.id = i.product_id;
    RETURN NULL;
END;
$$;

CREATE TRIGGER supplies_receive_trigger
    AFTER UPDATE ON supplies
    FOR EACH ROW WHEN (NEW.status = 'Принято' AND OLD.status <> 'Принято')
    EXECUTE FUNCTION supplies_receive();

CREATE FUNCTION supply_items_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_supply  supplies%ROWTYPE;
    v_product products%ROWTYPE;
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        SELECT * INTO v_supply FROM supplies WHERE id = OLD.supply_id;
        IF FOUND AND v_supply.status = 'Принято' THEN
            RAISE EXCEPTION 'Поставка № % уже принята: её строки нельзя изменять и удалять',
                v_supply.invoice_number;
        END IF;
        IF FOUND AND EXISTS (SELECT 1 FROM supplier_payments WHERE supply_id = OLD.supply_id) THEN
            RAISE EXCEPTION 'По поставке № % уже есть оплата: её строки нельзя изменять и удалять',
                v_supply.invoice_number;
        END IF;
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    SELECT * INTO v_supply FROM supplies WHERE id = NEW.supply_id;
    IF FOUND AND v_supply.status = 'Принято' THEN
        RAISE EXCEPTION 'Поставка № % уже принята: добавлять в неё строки нельзя', v_supply.invoice_number;
    END IF;
    SELECT * INTO v_product FROM products WHERE id = NEW.product_id;
    IF FOUND AND v_product.unit <> 'кг' AND NEW.quantity <> trunc(NEW.quantity) THEN
        RAISE EXCEPTION 'Товар «%» учитывается поштучно: количество должно быть целым', v_product.name;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER supply_items_guard_trigger
    BEFORE INSERT OR UPDATE OR DELETE ON supply_items
    FOR EACH ROW EXECUTE FUNCTION supply_items_guard();

-- Оплата не может превышать стоимость поставки (сумму её строк).
CREATE FUNCTION supplier_payments_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_supply  supplies%ROWTYPE;
    v_total   numeric;
    v_paid    numeric;
BEGIN
    SELECT * INTO v_supply FROM supplies WHERE id = NEW.supply_id;
    IF NOT FOUND THEN
        RETURN NEW;                 -- ошибку выдаст внешний ключ
    END IF;
    SELECT COALESCE(SUM(round(quantity * purchase_price, 2)), 0) INTO v_total
      FROM supply_items WHERE supply_id = NEW.supply_id;
    SELECT COALESCE(SUM(amount), 0) INTO v_paid
      FROM supplier_payments
     WHERE supply_id = NEW.supply_id AND id IS DISTINCT FROM NEW.id;
    IF v_paid + NEW.amount > v_total THEN
        RAISE EXCEPTION 'Оплата больше стоимости поставки № %: стоимость %, уже оплачено %, можно внести не больше %',
            v_supply.invoice_number, to_char(v_total, 'FM999999990.00'),
            to_char(v_paid, 'FM999999990.00'), to_char(v_total - v_paid, 'FM999999990.00');
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER supplier_payments_guard_trigger
    BEFORE INSERT OR UPDATE ON supplier_payments
    FOR EACH ROW EXECUTE FUNCTION supplier_payments_guard();

-- Договор с поставками нельзя передать другому поставщику или сдвинуть так,
-- чтобы поставки оказались вне срока его действия.
CREATE FUNCTION contracts_guard()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.supplier_id <> OLD.supplier_id
       AND EXISTS (SELECT 1 FROM supplies WHERE contract_id = NEW.id) THEN
        RAISE EXCEPTION 'По договору № % уже есть поставки: сменить поставщика нельзя', OLD.number;
    END IF;
    IF EXISTS (SELECT 1 FROM supplies s
                WHERE s.contract_id = NEW.id
                  AND (s.received_on < NEW.signed_on
                       OR s.received_on > COALESCE(NEW.valid_until, 'infinity'::date))) THEN
        RAISE EXCEPTION 'По договору № % есть поставки вне нового срока его действия', OLD.number;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER contracts_guard_trigger
    BEFORE UPDATE ON contracts
    FOR EACH ROW EXECUTE FUNCTION contracts_guard();

-- ================= 6. ТРИГГЕР: КРИТИЧЕСКИЙ ОСТАТОК ===================

CREATE FUNCTION products_stock_notify()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_crossed boolean := true;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        -- уведомляем в момент, когда остаток опустился до минимума
        v_crossed := OLD.min_stock = 0 OR OLD.stock_qty > OLD.min_stock;
    END IF;
    IF v_crossed AND NEW.min_stock > 0 AND NEW.stock_qty <= NEW.min_stock THEN
        INSERT INTO stock_notifications (product_id, stock_left)
        VALUES (NEW.id, NEW.stock_qty)
        ON CONFLICT (product_id) WHERE NOT is_processed DO NOTHING;
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER products_stock_notify_trigger
    AFTER INSERT OR UPDATE OF stock_qty, min_stock ON products
    FOR EACH ROW EXECUTE FUNCTION products_stock_notify();

-- ======================== 7. ПРЕДСТАВЛЕНИЯ ===========================

-- Итоги чеков: сумма без скидки, скидка, к оплате, в том числе НДС.
CREATE VIEW order_totals AS
SELECT o.id AS order_id,
       COALESCE(SUM(round(i.quantity * i.unit_price, 2)), 0) AS gross_sum,
       COALESCE(SUM(round(i.quantity * i.unit_price, 2)
                    - line_total(i.quantity, i.unit_price, i.discount_percent)), 0) AS discount_sum,
       COALESCE(SUM(line_total(i.quantity, i.unit_price, i.discount_percent)), 0) AS total_sum,
       COALESCE(SUM(round(line_total(i.quantity, i.unit_price, i.discount_percent)
                          * i.vat_rate / (100 + i.vat_rate), 2)), 0) AS vat_sum
  FROM orders o
  LEFT JOIN order_items i ON i.order_id = o.id
 GROUP BY o.id;

-- Баланс и уровень («статус») каждой дисконтной карты: накопленная сумма покупок
-- клиента, название уровня и скидка. У заблокированной карты скидка нулевая.
CREATE VIEW card_balances AS
SELECT d.id AS card_id,
       d.client_id,
       b.purchases_total,
       l.name AS level_name,
       CASE WHEN d.status = 'Активна' THEN COALESCE(l.discount_percent, 0) ELSE 0 END
           AS discount_percent
  FROM discount_cards d
 CROSS JOIN LATERAL (SELECT client_purchases(d.client_id) AS purchases_total) b
  LEFT JOIN LATERAL (SELECT x.name, x.discount_percent
                       FROM loyalty_levels x
                      WHERE x.min_total <= b.purchases_total
                      ORDER BY x.min_total DESC
                      LIMIT 1) l ON true;

-- Взаиморасчёты по поставкам: стоимость накладной, оплачено, осталось оплатить.
CREATE VIEW supply_settlements AS
SELECT s.id AS supply_id,
       s.contract_id,
       c.supplier_id,
       s.invoice_number,
       s.received_on,
       s.status,
       COALESCE(i.total, 0)                  AS supply_sum,
       COALESCE(p.paid, 0)                   AS paid_sum,
       COALESCE(i.total, 0) - COALESCE(p.paid, 0) AS left_sum
  FROM supplies s
  JOIN contracts c ON c.id = s.contract_id
  LEFT JOIN (SELECT supply_id, SUM(round(quantity * purchase_price, 2)) AS total
               FROM supply_items GROUP BY supply_id) i ON i.supply_id = s.id
  LEFT JOIN (SELECT supply_id, SUM(amount) AS paid
               FROM supplier_payments GROUP BY supply_id) p ON p.supply_id = s.id;

-- Взаиморасчёты по договорам, которые смотрит директор: поставлено (принятые поставки),
-- оплачено, сальдо. Сальдо больше нуля — мы должны поставщику, меньше нуля — аванс.
CREATE VIEW contract_settlements AS
SELECT c.id AS contract_id,
       c.supplier_id,
       COALESCE(SUM(v.supply_sum) FILTER (WHERE v.status = 'Принято'), 0) AS delivered_sum,
       COALESCE(SUM(v.paid_sum), 0)                                       AS paid_sum,
       COALESCE(SUM(v.supply_sum) FILTER (WHERE v.status = 'Принято'), 0)
           - COALESCE(SUM(v.paid_sum), 0)                                 AS balance_sum
  FROM contracts c
  LEFT JOIN supply_settlements v ON v.contract_id = c.id
 GROUP BY c.id, c.supplier_id;
