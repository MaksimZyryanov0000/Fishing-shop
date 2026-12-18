-- Проверка ограничений: КАЖДАЯ пронумерованная команда должна завершиться ошибкой.
-- Всё выполняется в одной транзакции и в конце откатывается: данные не меняются.
--   psql -h localhost -U postgres -d fishing_shop -f sql/checks.sql
SET client_encoding TO 'UTF8';
\set ON_ERROR_ROLLBACK on
BEGIN;

\echo '--- 1. Телефон не по маске (домен phone_ru)'
INSERT INTO clients (last_name, first_name, gender, phone)
VALUES ('Тестов', 'Тест', 'м', '89001112233');

\echo '--- 2. Сотрудник младше 18 лет'
INSERT INTO employees (last_name, first_name, job_title, birth_date, phone, passport, hired_on)
VALUES ('Юный', 'Пётр', 'Продавец-кассир', '2010-05-01', '+7 900 000-00-99', '0000 000099', '2026-01-10');

\echo '--- 3. Цена не больше нуля (домен money_amount)'
UPDATE products SET base_price = 0 WHERE article = 'WB-065';

\echo '--- 4. Повтор штрихкода'
INSERT INTO products (article, barcode, name, category_id, brand, base_price)
SELECT 'COPY-1', barcode, 'Копия', category_id, brand, 100 FROM products WHERE article = 'WB-065';

\echo '--- 5. Продажа товара, которого нет на складе'
INSERT INTO order_items (order_id, product_id, quantity)
SELECT o.id, p.id, 1 FROM orders o, products p
 WHERE o.receipt_number = 'ЧК-000003' AND p.article = 'EQ-VEST';

\echo '--- 6. Изменение строки оплаченного чека'
UPDATE order_items SET quantity = 2
 WHERE order_id = (SELECT id FROM orders WHERE receipt_number = 'ЧК-000002');

\echo '--- 7. Удаление оплаченного чека'
DELETE FROM orders WHERE receipt_number = 'ЧК-000001';

\echo '--- 8. Оплата без указания типа оплаты'
UPDATE orders SET status = 'Оплачен' WHERE receipt_number = 'ЧК-000003';

\echo '--- 9. Возврат большего количества, чем было продано'
INSERT INTO orders (receipt_number, shift_id, kind, original_order_id)
SELECT 'ВЗ-ТЕСТ', shift_id, 'возврат', id FROM orders WHERE receipt_number = 'ЧК-000001';
INSERT INTO order_items (order_id, product_id, quantity)
SELECT o.id, p.id, 10 FROM orders o, products p
 WHERE o.receipt_number = 'ВЗ-ТЕСТ' AND p.article = 'WB-065';

\echo '--- 10. Кассовая смена длиннее 24 часов'
INSERT INTO shifts (employee_id, cash_register_id, opened_at, closed_at)
VALUES ((SELECT id FROM employees WHERE passport = '0000 000001'),
        (SELECT id FROM cash_registers WHERE kkt_number = '0000000000000003'),
        '2026-12-10 09:00', '2026-12-11 10:00');

\echo '--- 11. Один сотрудник одновременно на двух кассах'
INSERT INTO shifts (employee_id, cash_register_id, opened_at, closed_at)
VALUES ((SELECT id FROM employees WHERE passport = '0000 000002'),
        (SELECT id FROM cash_registers WHERE kkt_number = '0000000000000003'),
        '2026-11-28 12:00', '2026-11-28 18:00');

\echo '--- 12. Удаление категории, в которой есть товары'
DELETE FROM categories WHERE name = 'Удилища';

\echo '--- 13. Изменение принятой поставки'
UPDATE supply_items SET quantity = 100
 WHERE supply_id = (SELECT id FROM supplies WHERE invoice_number = 'ПН-0001');

\echo '--- 14. Возврат по интернет-заказу, который ещё не выдан покупателю'
INSERT INTO orders (receipt_number, shift_id, kind, original_order_id)
SELECT 'ВЗ-ИМ', shift_id, 'возврат', id FROM orders WHERE receipt_number = 'ИМ-000002';

\echo '--- 15. Поставку оформляет не менеджер по закупкам, а продавец-кассир'
INSERT INTO supplies (contract_id, employee_id, invoice_number, received_on)
VALUES ((SELECT id FROM contracts WHERE number = 'Д-2026/01'),
        (SELECT id FROM employees WHERE passport = '0000 000002'),
        'ПН-ТЕСТ', '2026-12-10');

\echo '--- 16. Дата поставки вне срока действия договора'
INSERT INTO supplies (contract_id, employee_id, invoice_number, received_on)
VALUES ((SELECT id FROM contracts WHERE number = 'Д-2025/07'),
        (SELECT id FROM employees WHERE passport = '0000 000004'),
        'ПН-ТЕСТ', '2026-12-10');

\echo '--- 17. Второй договор у поставщика на те же даты'
INSERT INTO contracts (supplier_id, number, signed_on, valid_until)
VALUES ((SELECT id FROM suppliers WHERE inn = '7200000017'), 'Д-2026/99',
        '2026-06-01', '2026-12-31');

\echo '--- 18. Оплата больше стоимости поставки'
INSERT INTO supplier_payments (supply_id, payment_number, amount)
VALUES ((SELECT id FROM supplies WHERE invoice_number = 'ПН-0007'), 'ПП-ТЕСТ', 5000);

\echo '--- 19. Вторая действующая дисконтная карта у одного клиента'
INSERT INTO discount_cards (card_number, client_id)
VALUES ('200001', (SELECT id FROM clients WHERE phone = '+7 900 111-22-33'));

\echo '--- 20. Вес товара равен нулю'
UPDATE products SET weight_g = 0 WHERE article = 'WB-065';

ROLLBACK;
\echo '--- Готово: транзакция отменена, данные не изменились'
