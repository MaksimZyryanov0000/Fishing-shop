-- Учебные данные. Все люди, организации, адреса и номера вымышленные.
-- Номера id не пишутся: их выдаёт база, связи ищутся по понятным значениям.
SET client_encoding TO 'UTF8';

INSERT INTO stores (name, address, inn) VALUES
    ('Магазин «Учебный улов»', 'г. Тюмень, ул. Учебная, 1', '7200000000'),
    ('Пункт выдачи «Учебный улов»', 'г. Тюмень, ул. Примерная, 15', '7200000000');

INSERT INTO cash_registers (store_id, zone, kkt_number)
SELECT s.id, v.zone, v.kkt
  FROM (VALUES
        ('г. Тюмень, ул. Учебная, 1',    'Касса № 1, торговый зал',  '0000000000000001'),
        ('г. Тюмень, ул. Учебная, 1',    'Касса № 2, стойка выдачи', '0000000000000002'),
        ('г. Тюмень, ул. Примерная, 15', 'Касса № 1',                '0000000000000003')
       ) AS v(address, zone, kkt)
  JOIN stores s ON s.address = v.address;

INSERT INTO employees
    (last_name, first_name, middle_name, job_title, birth_date, phone, passport, hired_on) VALUES
    ('Ершов',    'Олег',  'Викторович', 'Директор',                '1980-03-15', '+7 900 000-00-01', '0000 000001', '2020-01-10'),
    ('Белова',   'Анна',  'Игоревна',   'Продавец-кассир',         '2001-07-22', '+7 900 000-00-02', '0000 000002', '2023-09-01'),
    ('Громов',   'Илья',  'Андреевич',  'Продавец-кассир',         '1998-11-05', '+7 900 000-00-03', '0000 000003', '2024-04-15'),
    ('Комарова', 'Мария', 'Олеговна',   'Менеджер по закупкам',    '1992-02-28', '+7 900 000-00-04', '0000 000004', '2021-06-01'),
    ('Орлов',    'Павел', 'Сергеевич',  'Системный администратор', '1995-09-09', '+7 900 000-00-05', '0000 000005', '2022-03-14');

INSERT INTO shifts (employee_id, cash_register_id, opened_at, closed_at)
SELECT e.id, r.id, v.opened_at::timestamp, v.closed_at::timestamp
  FROM (VALUES
        ('+7 900 000-00-02', '0000000000000001', '2026-11-28 09:00', '2026-11-28 21:00'),
        ('+7 900 000-00-03', '0000000000000002', '2026-12-01 10:00', '2026-12-01 22:00'),
        ('+7 900 000-00-02', '0000000000000001', '2026-12-04 09:00', '2026-12-04 21:00'),
        ('+7 900 000-00-03', '0000000000000001', '2026-12-05 09:00', NULL)
       ) AS v(phone, kkt, opened_at, closed_at)
  JOIN employees e      ON e.phone = v.phone
  JOIN cash_registers r ON r.kkt_number = v.kkt
 ORDER BY v.opened_at;

INSERT INTO loyalty_levels (name, min_total, discount_percent) VALUES
    ('Новичок',       0,  0),
    ('Рыбак',     10000,  3),
    ('Бывалый',   30000,  5),
    ('Трофейный', 70000, 10);

INSERT INTO clients
    (last_name, first_name, middle_name, gender, birth_date, phone, email, registered_on) VALUES
    ('Соколов',  'Дмитрий', 'Петрович',   'м', '1990-04-12', '+7 900 111-22-33', 'sokolov@example.com',  '2025-05-20'),
    ('Лебедева', 'Ольга',   'Николаевна', 'ж', '1987-08-30', '+7 900 222-33-44', 'lebedeva@example.com', '2025-09-02'),
    ('Морозов',  'Артём',   NULL,         'м', NULL,         '+7 900 333-44-55', NULL,                   '2026-11-30'),
    ('Тихонова', 'Елена',   'Сергеевна',  'ж', '1996-01-17', '+7 900 444-55-66', 'tihonova@example.com', '2026-02-11');

-- Карты ищутся по телефону клиента. У Лебедевой первую карту заблокировали (утеряна)
-- и выдали новую: накопленная сумма покупок считается по клиенту и не пропала.
-- У Морозова карты нет.
INSERT INTO discount_cards (card_number, client_id, issued_on, status)
SELECT v.card_number, c.id, v.issued_on::date, v.status
  FROM (VALUES
        ('100001', '+7 900 111-22-33', '2025-05-20', 'Активна'),
        ('090001', '+7 900 222-33-44', '2025-09-02', 'Заблокирована'),
        ('100002', '+7 900 222-33-44', '2026-03-10', 'Активна'),
        ('100003', '+7 900 444-55-66', '2026-02-11', 'Активна')
       ) AS v(card_number, phone, issued_on, status)
  JOIN clients c ON c.phone = v.phone
 ORDER BY v.issued_on, v.card_number;

INSERT INTO categories (name, section_code, description, discounts_allowed) VALUES
    ('Удилища',             'A-01', 'Спиннинги, поплавочные и фидерные удилища', true),
    ('Катушки',             'A-02', 'Безынерционные и мультипликаторные катушки', true),
    ('Приманки',            'B-01', 'Воблеры, блёсны, силиконовые приманки', true),
    ('Живая наживка',       'B-02', 'Мотыль, червь, опарыш. Дисконтная карта не действует', false),
    ('Прикормка и грузила', 'B-03', 'Весовые и фасованные товары', true),
    ('Экипировка',          'C-01', 'Одежда, обувь, средства безопасности', true);

INSERT INTO products
    (article, barcode, name, category_id, brand, unit, length_m, test_min_g, test_max_g,
     material, weight_g, description, base_price, stock_qty, min_stock)
SELECT v.article, v.barcode, v.name, c.id, v.brand, v.unit,
       v.length_m::numeric, v.test_min::numeric, v.test_max::numeric,
       v.material, v.weight::numeric, v.description, v.price, v.stock, v.min_stock
  FROM (VALUES
        ('SP-UL-210', '4600000000015', 'Спиннинг «Ручей» ультралайт 2,10 м', 'Удилища', 'RiverLine', 'шт', '2.10', '1',  '7',  'карбон', '105',
            'Лёгкий спиннинг для окуня, форели и хариуса на микроприманки.', 5490, 12,    3),
        ('SP-M-240',  '4600000000022', 'Спиннинг «Плёс» 2,40 м',             'Удилища', 'RiverLine', 'шт', '2.40', '10', '30', 'карбон', '150',
            'Универсальный спиннинг средней мощности для щуки и судака с берега.', 4290,  5,    2),
        ('RL-2500',   '4600000000039', 'Катушка безынерционная 2500',        'Катушки', 'NordFish',  'шт', NULL,   NULL, NULL, 'алюминий', '265',
            'Катушка с передним фрикционом для лёгких и средних спиннингов.', 3790, 8,   2),
        ('WB-065',    '4600000000046', 'Воблер «Малёк» 65 мм',               'Приманки', 'NordFish', 'шт', NULL,   NULL, NULL, 'пластик', '6.5',
            'Плавающий воблер с заглублением до 0,5 м для окуня и голавля.', 450, 40,   10),
        ('BL-007',    '4600000000053', 'Блесна колеблющаяся 7 г',            'Приманки', 'Тайга',    'шт', NULL,   NULL, NULL, 'латунь',  '7',
            'Колеблющаяся блесна для щуки и окуня.', 220,  4,   10),
        ('LB-MOT',    '4600000000060', 'Мотыль живой, коробка',              'Живая наживка', 'Местная наживка', 'упак', NULL, NULL, NULL, NULL, '50',
            'Живой мотыль для поплавочной ловли; хранить в прохладе.', 120, 25, 5),
        ('LB-CHR',    '4600000000077', 'Червь дождевой, банка',              'Живая наживка', 'Местная наживка', 'упак', NULL, NULL, NULL, NULL, '100',
            'Дождевой червь в банке с землёй для ловли на поплавок и донку.', 100, 18, 5),
        ('FD-LESH',   '4600000000084', 'Прикормка «Лещ», весовая',           'Прикормка и грузила', 'Тайга', 'кг', NULL, NULL, NULL, NULL, NULL,
            'Готовая прикормка для ловли леща; продаётся на вес.', 380, 35.5,  5),
        ('GR-OL',     '4600000000091', 'Грузило-оливка, весовое',            'Прикормка и грузила', 'Тайга', 'кг', NULL, NULL, NULL, 'свинец', NULL,
            'Свинцовые грузила-оливки; продаются на вес.', 900, 7.25, 1),
        ('EQ-BOOT',   '4600000000107', 'Сапоги забродные',                   'Экипировка', 'NordFish', 'шт', NULL, NULL, NULL, 'ПВХ', '2400',
            'Забродные сапоги из ПВХ с утеплённым вкладышем.', 6990,  6,    2),
        ('EQ-VEST',   '4600000000114', 'Жилет спасательный',                 'Экипировка', 'NordFish', 'шт', NULL, NULL, NULL, 'нейлон', '650',
            'Спасательный жилет для рыбалки с лодки.', 3200,  0,    2)
       ) AS v(article, barcode, name, category, brand, unit, length_m, test_min, test_max,
              material, weight, description, price, stock, min_stock)
  JOIN categories c ON c.name = v.category
 ORDER BY v.barcode;

INSERT INTO promotions (name, category_id, discount_percent, starts_on, ends_on)
SELECT v.name, c.id, v.percent, v.starts_on::date, v.ends_on::date
  FROM (VALUES
        ('Осенняя распродажа приманок',      'Приманки',   10, '2026-10-01', '2026-10-31'),
        ('Декабрьская скидка на экипировку', 'Экипировка',  7, '2026-12-01', '2026-12-31')
       ) AS v(name, category, percent, starts_on, ends_on)
  JOIN categories c ON c.name = v.category
 ORDER BY v.starts_on;

INSERT INTO suppliers (name, inn, kpp, legal_address, contact_person, phone) VALUES
    ('ООО «Пример-Снасть»', '7200000017', '720001001', 'г. Тюмень, ул. Складская, 5',
        'Зайцев Роман',   '+7 900 555-66-77'),
    ('ИП Рыбаков С. А.',    '720000000024', NULL,      'г. Тюмень, ул. Образцовая, 8',
        'Рыбаков Сергей', '+7 900 666-77-88'),
    ('ООО «Образец-Экип»',  '7200000031', '720301001', 'г. Екатеринбург, ул. Тестовая, 12',
        'Ильина Дарья',   '+7 900 777-88-99');

-- Договоры. С «Пример-Снастью» сначала работали по Д-2025/07, потом заключили новый:
-- старый договор остался в таблице, а не был затёрт.
INSERT INTO contracts (supplier_id, number, signed_on, valid_until)
SELECT s.id, v.number, v.signed_on::date, v.valid_until::date
  FROM (VALUES
        ('7200000017',   'Д-2025/07', '2025-03-01', '2025-12-31'),
        ('7200000017',   'Д-2026/01', '2026-01-01', NULL),
        ('720000000024', 'Д-2026/02', '2026-02-01', '2027-01-31'),
        ('7200000031',   'Д-2026/03', '2026-03-15', '2027-03-14')
       ) AS v(inn, number, signed_on, valid_until)
  JOIN suppliers s ON s.inn = v.inn
 ORDER BY v.signed_on, v.number;

-- ---------- Поставки: сначала «В пути», затем строки, затем приёмка ----------
-- Все накладные оформила менеджер по закупкам (кладовщик) Комарова.
INSERT INTO supplies (contract_id, employee_id, invoice_number, received_on)
SELECT c.id, e.id, v.number, v.received_on::date
  FROM (VALUES
        ('Д-2025/07', 'ПН-0090', '2025-11-14'),
        ('Д-2026/01', 'ПН-0001', '2026-11-20'),
        ('Д-2026/02', 'ПН-0007', '2026-11-27'),
        ('Д-2026/03', 'ПН-0103', '2026-12-08')
       ) AS v(contract, number, received_on)
  JOIN contracts c ON c.number = v.contract
  JOIN employees e ON e.phone = '+7 900 000-00-04'
 ORDER BY v.received_on;

INSERT INTO supply_items (supply_id, product_id, quantity, purchase_price)
SELECT s.id, p.id, v.quantity, v.price
  FROM (VALUES
        ('ПН-0090', 'WB-065',    10,  230),
        ('ПН-0001', 'SP-UL-210',  5, 3300),
        ('ПН-0001', 'RL-2500',    4, 2200),
        ('ПН-0001', 'WB-065',    20,  240),
        ('ПН-0007', 'LB-MOT',    30,   60),
        ('ПН-0007', 'LB-CHR',    20,   45),
        ('ПН-0103', 'EQ-VEST',   10, 1900),
        ('ПН-0103', 'EQ-BOOT',    4, 4300)
       ) AS v(number, article, quantity, price)
  JOIN supplies s ON s.invoice_number = v.number
  JOIN products p ON p.article = v.article;

UPDATE supplies SET status = 'Принято'     WHERE invoice_number IN ('ПН-0001', 'ПН-0007');
-- по старой накладной нашли расхождения: на склад она не поступила
UPDATE supplies SET status = 'Расхождения' WHERE invoice_number = 'ПН-0090';

-- ---------- Оплаты поставщикам ----------
-- ПН-0001 оплачена полностью двумя платежами; ПН-0007 принята, но не оплачена
-- (долг); за ПН-0103, которая ещё в пути, внесён аванс.
INSERT INTO supplier_payments (supply_id, payment_number, paid_on, amount, method)
SELECT s.id, v.number, v.paid_on::date, v.amount, v.method
  FROM (VALUES
        ('ПН-0001', 'ПП-000101', '2026-11-22', 20000, 'безналичные'),
        ('ПН-0001', 'ПП-000108', '2026-12-02', 10100, 'безналичные'),
        ('ПН-0103', 'ПП-000112', '2026-12-03', 10000, 'безналичные')
       ) AS v(invoice, number, paid_on, amount, method)
  JOIN supplies s ON s.invoice_number = v.invoice
 ORDER BY v.paid_on;

-- ---------- Чеки: «Новый» → строки → оплата ----------
-- Цену, скидку и ставку НДС в строках подставляет триггер order_items_guard.

-- 1. Первая покупка Соколова по карте
INSERT INTO orders (receipt_number, created_at, shift_id, client_id, payment_type)
VALUES ('ЧК-000001', '2026-11-28 12:15',
        (SELECT id FROM shifts WHERE opened_at = '2026-11-28 09:00'),
        (SELECT client_id FROM discount_cards WHERE card_number = '100001'), 'карта');
INSERT INTO order_items (order_id, product_id, quantity)
SELECT o.id, p.id, v.quantity
  FROM (VALUES ('SP-UL-210', 1), ('RL-2500', 1), ('WB-065', 4)) AS v(article, quantity)
  JOIN products p ON p.article = v.article
  JOIN orders o   ON o.receipt_number = 'ЧК-000001';
UPDATE orders SET status = 'Оплачен' WHERE receipt_number = 'ЧК-000001';
UPDATE orders SET status = 'Выдан'   WHERE receipt_number = 'ЧК-000001';

-- 2. Вторая покупка: уже действует скидка по карте и акция на экипировку,
--    а на живую наживку карта не распространяется
INSERT INTO orders (receipt_number, created_at, shift_id, client_id, payment_type)
VALUES ('ЧК-000002', '2026-12-01 17:40',
        (SELECT id FROM shifts WHERE opened_at = '2026-12-01 10:00'),
        (SELECT client_id FROM discount_cards WHERE card_number = '100001'), 'наличные');
INSERT INTO order_items (order_id, product_id, quantity)
SELECT o.id, p.id, v.quantity
  FROM (VALUES ('EQ-BOOT', 1), ('LB-MOT', 3), ('FD-LESH', 1.5)) AS v(article, quantity)
  JOIN products p ON p.article = v.article
  JOIN orders o   ON o.receipt_number = 'ЧК-000002';
UPDATE orders SET status = 'Оплачен' WHERE receipt_number = 'ЧК-000002';

-- 3. Чек возврата: один воблер из чека ЧК-000001
INSERT INTO orders (receipt_number, created_at, shift_id, kind, original_order_id, payment_type)
VALUES ('ВЗ-000001', '2026-12-04 10:05',
        (SELECT id FROM shifts WHERE opened_at = '2026-12-04 09:00'),
        'возврат',
        (SELECT id FROM orders WHERE receipt_number = 'ЧК-000001'), 'карта');
INSERT INTO order_items (order_id, product_id, quantity)
VALUES ((SELECT id FROM orders WHERE receipt_number = 'ВЗ-000001'),
        (SELECT id FROM products WHERE article = 'WB-065'), 1);
UPDATE orders SET status = 'Оплачен' WHERE receipt_number = 'ВЗ-000001';

-- 4. Интернет-предзаказ товара, которого сейчас нет на складе
INSERT INTO orders (receipt_number, created_at, shift_id, client_id, channel, is_preorder, payment_type)
VALUES ('ИМ-000001', '2026-12-04 15:30',
        (SELECT id FROM shifts WHERE opened_at = '2026-12-04 09:00'),
        (SELECT client_id FROM discount_cards WHERE card_number = '100003'), 'интернет', true, 'онлайн');
INSERT INTO order_items (order_id, product_id, quantity)
VALUES ((SELECT id FROM orders WHERE receipt_number = 'ИМ-000001'),
        (SELECT id FROM products WHERE article = 'EQ-VEST'), 1);
UPDATE orders SET status = 'Оплачен' WHERE receipt_number = 'ИМ-000001';

-- 5. Обычный интернет-заказ, сейчас собирается на складе
INSERT INTO orders (receipt_number, created_at, shift_id, client_id, channel, payment_type)
VALUES ('ИМ-000002', '2026-12-05 09:20',
        (SELECT id FROM shifts WHERE opened_at = '2026-12-05 09:00'),
        (SELECT client_id FROM discount_cards WHERE card_number = '100002'), 'интернет', 'онлайн');
INSERT INTO order_items (order_id, product_id, quantity)
SELECT o.id, p.id, v.quantity
  FROM (VALUES ('RL-2500', 1), ('BL-007', 2)) AS v(article, quantity)
  JOIN products p ON p.article = v.article
  JOIN orders o   ON o.receipt_number = 'ИМ-000002';
UPDATE orders SET status = 'Оплачен'    WHERE receipt_number = 'ИМ-000002';
UPDATE orders SET status = 'Собирается' WHERE receipt_number = 'ИМ-000002';

-- 6. Открытый чек, ещё не оплачен: его можно редактировать
INSERT INTO orders (receipt_number, created_at, shift_id, client_id)
VALUES ('ЧК-000003', '2026-12-05 11:00',
        (SELECT id FROM shifts WHERE opened_at = '2026-12-05 09:00'),
        (SELECT id FROM clients WHERE phone = '+7 900 333-44-55'));
INSERT INTO order_items (order_id, product_id, quantity)
SELECT o.id, p.id, v.quantity
  FROM (VALUES ('SP-M-240', 1), ('LB-CHR', 2)) AS v(article, quantity)
  JOIN products p ON p.article = v.article
  JOIN orders o   ON o.receipt_number = 'ЧК-000003';
