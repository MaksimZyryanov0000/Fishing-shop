"""Перевод отказов базы данных в понятные сообщения."""

# имя ограничения в базе -> объяснение для пользователя
CONSTRAINTS = {
    "phone_ru_format": "Телефон должен быть в формате +7 XXX XXX-XX-XX.",
    "inn_code_format": "ИНН состоит из 10 или 12 цифр.",
    "person_name_filled": "Фамилия, имя и отчество не могут состоять из пробелов.",
    "title_text_filled": "Название не может быть пустым.",
    "address_text_filled": "Адрес не может быть пустым.",
    "doc_number_filled": "Номер документа не может быть пустым.",
    "birthday_real": "Дата рождения должна быть позже 1900 года и не в будущем.",
    "money_amount_positive": "Цена должна быть больше нуля.",
    "item_quantity_positive": "Количество должно быть больше нуля.",
    "stock_quantity_not_negative": "Остаток не может быть отрицательным.",
    "percent_value_range": "Скидка задаётся числом от 0 до 100.",
    "vat_value_known": "Ставка НДС: 0, 5, 7, 10 или 22 %.",
    "stores_address_unique": "Торговая точка с таким адресом уже есть.",
    "cash_registers_kkt_unique": "Касса с таким номером ККТ уже есть.",
    "cash_registers_zone_unique": "В этой торговой точке такая кассовая зона уже есть.",
    "cash_registers_zone_filled": "Название кассовой зоны не может быть пустым.",
    "cash_registers_kkt_format": "Номер ККТ состоит из 10–20 цифр.",
    "employees_phone_unique": "Сотрудник с таким телефоном уже есть.",
    "employees_passport_unique": "Сотрудник с такими паспортными данными уже есть.",
    "employees_passport_format": "Паспорт записывается как «1234 567890».",
    "employees_known_job": "Выберите должность из списка.",
    "employees_adult": "На дату приёма сотруднику должно быть не меньше 18 лет.",
    "shifts_length": "Смена должна закрываться позже открытия и длиться не более 24 часов.",
    "shifts_employee_busy": "У этого сотрудника уже есть смена на это время.",
    "shifts_register_busy": "Эта касса уже занята другой сменой на это время.",
    "loyalty_levels_name_unique": "Уровень с таким названием уже есть.",
    "loyalty_levels_total_unique": "Уровень с такой пороговой суммой уже есть.",
    "loyalty_levels_total_not_negative": "Пороговая сумма не может быть отрицательной.",
    "clients_phone_unique": "Клиент с таким телефоном уже есть.",
    "clients_email_unique": "Клиент с таким e-mail уже есть.",
    "clients_known_gender": "Пол: «м» или «ж».",
    "clients_email_format": "Проверьте адрес электронной почты.",
    "discount_cards_number_unique": "Карта с таким номером уже есть.",
    "discount_cards_number_format": "Номер карты состоит из 6–20 цифр.",
    "discount_cards_known_status": "Статус карты: «Активна» или «Заблокирована».",
    "discount_cards_one_active": "У клиента уже есть действующая карта: сначала заблокируйте прежнюю.",
    "categories_name_unique": "Категория с таким названием уже есть.",
    "categories_section_unique": "Эта секция склада уже занята другой категорией.",
    "categories_section_filled": "Укажите секцию склада.",
    "products_article_unique": "Товар с таким артикулом уже есть.",
    "products_barcode_unique": "Товар с таким штрихкодом уже есть.",
    "products_article_filled": "Артикул не может быть пустым.",
    "products_brand_filled": "Укажите бренд.",
    "products_barcode_format": "Штрихкод состоит из 8–14 цифр.",
    "products_known_unit": "Единица измерения: шт, кг или упак.",
    "products_length_positive": "Длина должна быть больше нуля.",
    "products_weight_positive": "Вес должен быть больше нуля.",
    "products_description_filled": "Описание не может состоять из одних пробелов.",
    "products_test_range": "Тест задаётся двумя числами: «от» не больше «до».",
    "products_whole_pieces": "Для штук и упаковок остатки должны быть целыми числами.",
    "promotions_not_zero": "Скидка по акции должна быть больше нуля.",
    "promotions_dates": "Конец акции не может быть раньше начала.",
    "promotions_no_overlap": "На эту категорию в эти даты уже действует другая акция.",
    "suppliers_inn_unique": "Поставщик с таким ИНН уже есть.",
    "suppliers_contact_filled": "Укажите контактное лицо.",
    "suppliers_kpp_format": "КПП состоит из 9 цифр.",
    "suppliers_kpp_required": "Для организации (ИНН из 10 цифр) нужно указать КПП.",
    "contracts_number_unique": "У этого поставщика уже есть договор с таким номером.",
    "contracts_period": "Договор не может заканчиваться раньше, чем он заключён.",
    "contracts_no_overlap": "У поставщика уже действует другой договор в эти даты: "
                            "сначала укажите дату окончания прежнего.",
    "supplies_invoice_unique": "По этому договору уже есть накладная с таким номером.",
    "supplies_known_status": "Выберите статус поставки из списка.",
    "supply_items_product_once": "Этот товар уже есть в поставке: измените существующую строку.",
    "supplier_payments_number_unique": "Платёжный документ с таким номером уже есть.",
    "supplier_payments_known_method": "Способ оплаты: безналичные или наличные.",
    "supplier_payments_not_future": "Дата оплаты не может быть в будущем.",
    "orders_number_unique": "Чек с таким номером уже есть.",
    "orders_known_channel": "Канал продажи: касса или интернет.",
    "orders_known_kind": "Вид чека: продажа или возврат.",
    "orders_known_payment": "Тип оплаты: наличные, карта или онлайн.",
    "orders_known_status": "Выберите статус из списка.",
    "orders_payment_required": "Нельзя оформить продажу без указания типа оплаты.",
    "orders_return_link": "У чека возврата должен быть выбран исходный чек, у продажи — нет.",
    "orders_preorder_online": "Предзаказ бывает только у интернет-продажи.",
    "order_items_product_once": "Этот товар уже есть в чеке: измените количество в его строке.",
}

# что сказать, если ограничение не из списка выше
FALLBACKS = {
    "23502": "Не заполнено обязательное поле.",
    "23505": "Такая запись уже есть.",
    "23514": "Значение не прошло проверку, заданную в базе данных.",
    "23P01": "Запись пересекается по времени или периоду с уже существующей.",
}


def explain(error, table, tables, deleting=False):
    """Возвращает (понятное сообщение, технические подробности)."""
    diag = error.diag
    raw = diag.message_primary or str(error).strip()
    code = error.sqlstate or ""
    details = f"SQLSTATE {code}: {raw}" if code else raw
    if diag.constraint_name:
        details += f" [ограничение {diag.constraint_name}]"

    if code == "P0001":                       # RAISE EXCEPTION в наших триггерах
        return raw, details
    if diag.constraint_name in CONSTRAINTS:
        return CONSTRAINTS[diag.constraint_name], details
    if code == "23502":                       # NOT NULL
        field = table.field(diag.column_name or "")
        name = field.label if field else diag.column_name
        return f"Не заполнено обязательное поле «{name}».", details
    if code == "23503":                       # внешний ключ
        if deleting:
            other = tables.get(diag.table_name or "")
            where = f" в разделе «{other.title}»" if other else ""
            return f"Нельзя удалить запись: на неё есть ссылки{where}.", details
        return "Выбранной связанной записи не существует.", details
    if code in ("22P02", "22007", "22008"):
        return "Неверный формат числа или даты.", details
    if code == "22001":
        return "Слишком длинный текст в одном из полей.", details
    if code == "22003":
        return "Слишком большое число в одном из полей.", details
    if code in FALLBACKS:
        return FALLBACKS[code], details
    return "База данных отклонила операцию.", details
