"""Описание всех таблиц базы для интерфейса.

Экраны «список / добавление / изменение / удаление» строятся по этому
описанию. Имена таблиц и столбцов берутся только отсюда, а значения,
введённые пользователем, всегда передаются в запрос параметрами.
"""
from dataclasses import dataclass


@dataclass(frozen=True)
class Field:
    name: str                 # имя столбца
    label: str                # подпись в интерфейсе
    type: str = "text"        # text, textarea, number, money, date, datetime,
                              # bool, choice, fk
    required: bool = False    # звёздочка в форме (проверяет сама база)
    choices: tuple = ()       # значения для type="choice"
    ref: str = ""             # связанная таблица для type="fk"
    hint: str = ""            # подсказка под полем
    initial: object = None    # значение в пустой форме
    db_default: bool = False  # если пусто при добавлении, значение даст база
    in_list: bool = True      # показывать ли столбец в списке
    masked: bool = False      # скрывать часть значения в списке
    nowrap: bool = False      # не переносить значение в списке на другую строку


@dataclass(frozen=True)
class Table:
    name: str
    title: str                # заголовок списка
    add_title: str            # заголовок формы добавления
    about: str                # пояснение на странице
    label_sql: str            # запрос «id, label» — как называть запись
    fields: tuple
    short_sql: str = ""        # короткая подпись для ячеек списка (по умолчанию label_sql)
    extra: tuple = ()         # вычисляемые столбцы списка: (подпись, SQL, тип)
    order_by: str = "t.id"
    children: tuple = ()      # строки документа: (таблица, поле ссылки)
    parent: str = ""          # поле ссылки на документ у строки документа

    def field(self, name):
        return next((f for f in self.fields if f.name == name), None)


GENDERS = ("м", "ж")
JOBS = ("Системный администратор", "Продавец-кассир",
        "Менеджер по закупкам", "Директор")
UNITS = ("шт", "кг", "упак")
VAT_RATES = ("22", "10", "7", "5", "0")
SUPPLY_STATUSES = ("В пути", "Принято", "Расхождения")
ORDER_STATUSES = ("Новый", "Оплачен", "Собирается", "Готов к выдаче",
                  "Выдан", "Отменён")
CHANNELS = ("касса", "интернет")
KINDS = ("продажа", "возврат")
PAYMENTS = ("наличные", "карта", "онлайн")
CARD_STATUSES = ("Активна", "Заблокирована")
SUPPLIER_PAYMENT_METHODS = ("безналичные", "наличные")

PHONE_HINT = "Формат: +7 900 123-45-67"
AUTO_HINT = "Можно оставить пустым — база подставит сама"

_TABLES = (
    # ---------------------------------------------------------------- продажи
    Table(
        name="orders",
        short_sql="SELECT o.id, o.receipt_number AS label FROM orders o",
        title="Чеки и заказы",
        add_title="Новый чек",
        about="Сначала создайте чек в статусе «Новый», добавьте строки, затем "
              "смените статус на «Оплачен». После оплаты можно менять только статус.",
        label_sql="SELECT o.id, o.receipt_number || ' от ' || "
                  "to_char(o.created_at, 'DD.MM.YYYY') || ' (' || o.kind || ')' AS label "
                  "FROM orders o",
        fields=(
            Field("receipt_number", "Номер чека", required=True, nowrap=True),
            Field("created_at", "Дата и время", "datetime", db_default=True,
                  hint="Пусто — текущее время"),
            Field("shift_id", "Смена (кассир и касса)", "fk", True, ref="shifts"),
            Field("client_id", "Покупатель", "fk", ref="clients",
                  hint="Пусто — покупатель без регистрации"),
            Field("channel", "Канал продажи", "choice", True, CHANNELS,
                  initial="касса", db_default=True),
            Field("kind", "Вид чека", "choice", True, KINDS,
                  initial="продажа", db_default=True),
            Field("original_order_id", "Исходный чек (для возврата)", "fk", ref="orders", in_list=False),
            Field("payment_type", "Тип оплаты", "choice", choices=PAYMENTS,
                  hint="Обязателен при оплате"),
            Field("is_preorder", "Интернет-предзаказ", "bool", initial=False, in_list=False),
            Field("status", "Статус", "choice", True, ORDER_STATUSES,
                  initial="Новый", db_default=True),
        ),
        extra=(("К оплате, ₽",
                "(SELECT v.total_sum FROM order_totals v WHERE v.order_id = t.id)",
                "money"),),
        order_by="t.created_at DESC, t.id DESC",
        children=(("order_items", "order_id"),),
    ),
    Table(
        name="order_items",
        title="Строки чеков",
        add_title="Новая строка чека",
        about="Цена, скидка и НДС подставляются базой и фиксируются на момент продажи.",
        label_sql="SELECT i.id, o.receipt_number || ': ' || p.name AS label "
                  "FROM order_items i JOIN orders o ON o.id = i.order_id "
                  "JOIN products p ON p.id = i.product_id",
        fields=(
            Field("order_id", "Чек", "fk", True, ref="orders"),
            Field("product_id", "Товар", "fk", True, ref="products"),
            Field("quantity", "Количество", "number", True),
            Field("unit_price", "Цена за единицу, ₽", "money", hint=AUTO_HINT),
            Field("discount_percent", "Скидка, %", "number",
                  hint="Пусто — скидка по карте плюс акция"),
            Field("vat_rate", "НДС, %", "choice", choices=VAT_RATES, hint=AUTO_HINT),
        ),
        extra=(("Сумма строки, ₽",
                "line_total(t.quantity, t.unit_price, t.discount_percent)", "money"),),
        order_by="t.order_id DESC, t.id",
        parent="order_id",
    ),
    Table(
        name="clients",
        short_sql="SELECT c.id, c.last_name || ' ' || left(c.first_name, 1) || '.' || COALESCE(' ' || left(c.middle_name, 1) || '.', '') AS label FROM clients c",
        title="Клиенты",
        add_title="Новый клиент",
        about="Накопленная сумма и скидка вычисляются по оплаченным чекам. "
              "Дисконтные карты ведутся в отдельном разделе.",
        label_sql="SELECT c.id, concat_ws(' ', c.last_name, c.first_name, c.middle_name) "
                  "|| ', ' || c.phone AS label FROM clients c",
        fields=(
            Field("last_name", "Фамилия", required=True),
            Field("first_name", "Имя", required=True),
            Field("middle_name", "Отчество"),
            Field("gender", "Пол", "choice", True, GENDERS),
            Field("birth_date", "Дата рождения", "date"),
            Field("phone", "Телефон", required=True, hint=PHONE_HINT, nowrap=True),
            Field("email", "E-mail"),
            Field("registered_on", "Дата регистрации", "date", db_default=True,
                  hint="Пусто — сегодня"),
        ),
        extra=(("Дисконтная карта",
                "(SELECT d.card_number FROM discount_cards d "
                "WHERE d.client_id = t.id AND d.status = 'Активна')", "text"),
               ("Накоплено, ₽", "client_purchases(t.id)", "money"),
               ("Скидка по карте, %", "card_discount(t.id)", "number")),
        order_by="t.last_name, t.first_name",
    ),
    Table(
        name="discount_cards",
        title="Дисконтные карты",
        add_title="Новая дисконтная карта",
        about="Карта привязана к клиенту (а значит, к его телефону). Действующая карта "
              "у клиента одна, утерянную блокируют. Уровень и скидка вычисляются по "
              "накопленной сумме покупок.",
        label_sql="SELECT d.id, d.card_number || ' — ' || c.last_name || ' ' || c.first_name "
                  "AS label FROM discount_cards d JOIN clients c ON c.id = d.client_id",
        fields=(
            Field("card_number", "Номер карты", required=True, hint="6–20 цифр", nowrap=True),
            Field("client_id", "Клиент", "fk", True, ref="clients"),
            Field("issued_on", "Дата выдачи", "date", db_default=True, hint="Пусто — сегодня"),
            Field("status", "Статус карты", "choice", True, CARD_STATUSES,
                  initial="Активна", db_default=True),
        ),
        extra=(("Накоплено, ₽", "client_purchases(t.client_id)", "money"),
               ("Уровень",
                "(SELECT b.level_name FROM card_balances b WHERE b.card_id = t.id)", "text"),
               ("Скидка, %",
                "(SELECT b.discount_percent FROM card_balances b WHERE b.card_id = t.id)",
                "number")),
        order_by="t.card_number",
    ),
    Table(
        name="loyalty_levels",
        title="Уровни скидки",
        add_title="Новый уровень скидки",
        about="Уровень («статус») карты определяется накопленной суммой покупок: "
              "чем она больше, тем выше скидка.",
        label_sql="SELECT l.id, l.name AS label FROM loyalty_levels l",
        fields=(
            Field("name", "Название", required=True),
            Field("min_total", "Покупки от, ₽", "money", True),
            Field("discount_percent", "Скидка, %", "number", True),
        ),
        order_by="t.min_total",
    ),
    Table(
        name="promotions",
        title="Акции",
        add_title="Новая акция",
        about="Скидка на категорию в указанные даты. Периоды одной категории не пересекаются.",
        label_sql="SELECT a.id, a.name AS label FROM promotions a",
        fields=(
            Field("name", "Название", required=True),
            Field("category_id", "Категория", "fk", True, ref="categories"),
            Field("discount_percent", "Скидка, %", "number", True),
            Field("starts_on", "Начало", "date", True),
            Field("ends_on", "Конец", "date", True),
        ),
        order_by="t.starts_on DESC",
    ),
    # ------------------------------------------------------- склад и закупки
    Table(
        name="products",
        title="Товары",
        add_title="Новый товар",
        about="Поиск работает по артикулу, штрихкоду, названию, бренду и категории.",
        label_sql="SELECT p.id, p.article || ' — ' || p.name AS label FROM products p",
        fields=(
            Field("article", "Артикул", required=True, nowrap=True),
            Field("barcode", "Штрихкод", required=True, hint="8–14 цифр", nowrap=True),
            Field("name", "Наименование", required=True),
            Field("category_id", "Категория", "fk", True, ref="categories"),
            Field("brand", "Бренд", required=True),
            Field("unit", "Ед. изм.", "choice", True, UNITS, initial="шт", db_default=True),
            Field("length_m", "Длина, м", "number", in_list=False),
            Field("test_min_g", "Тест от, г", "number", in_list=False),
            Field("test_max_g", "Тест до, г", "number", in_list=False),
            Field("material", "Материал", in_list=False),
            Field("weight_g", "Вес, г", "number", in_list=False, hint="Вес одной единицы; у весового товара пусто"),
            Field("description", "Описание", "textarea", in_list=False),
            Field("base_price", "Базовая цена, ₽", "money", True),
            Field("vat_rate", "НДС, %", "choice", True, VAT_RATES, initial="22",
                  db_default=True, in_list=False),
            Field("stock_qty", "Остаток", "number", True, initial="0", db_default=True),
            Field("min_stock", "Мин. остаток", "number", True, initial="0", db_default=True),
        ),
        extra=(("Характеристики",
                "concat_ws(', ', replace(trim_scale(t.length_m)::text, '.', ',') || ' м', "
                "'тест ' || replace(trim_scale(t.test_min_g)::text, '.', ',') || '–' "
                "|| replace(trim_scale(t.test_max_g)::text, '.', ',') || ' г', "
                "'вес ' || replace(trim_scale(t.weight_g)::text, '.', ',') || ' г', "
                "t.material)", "text"),),
        order_by="t.name",
    ),
    Table(
        name="categories",
        title="Категории товаров",
        add_title="Новая категория",
        about="Флажок «Действует скидка по карте» снят у живой наживки.",
        label_sql="SELECT c.id, c.name AS label FROM categories c",
        fields=(
            Field("name", "Название", required=True),
            Field("section_code", "Секция склада", required=True, nowrap=True),
            Field("description", "Описание", "textarea"),
            Field("discounts_allowed", "Действует скидка по карте", "bool", initial=True),
        ),
        order_by="t.section_code",
    ),
    Table(
        name="supplies",
        short_sql="SELECT s.id, s.invoice_number || ' · ' || sp.name AS label FROM supplies s "
                  "JOIN contracts c ON c.id = s.contract_id JOIN suppliers sp ON sp.id = c.supplier_id",
        title="Поставки",
        add_title="Новая поставка",
        about="Поставка идёт по договору, накладную оформляет менеджер по закупкам. "
              "Создайте поставку «В пути», добавьте строки, затем смените статус на "
              "«Принято» — товар поступит на склад. Оплаты поставщику вносятся ниже.",
        label_sql="SELECT s.id, s.invoice_number || ' · ' || sp.name || ' · ' || "
                  "to_char(s.received_on, 'DD.MM.YYYY') AS label "
                  "FROM supplies s JOIN contracts c ON c.id = s.contract_id "
                  "JOIN suppliers sp ON sp.id = c.supplier_id",
        fields=(
            Field("contract_id", "Договор (поставщик)", "fk", True, ref="contracts"),
            Field("employee_id", "Принял (менеджер по закупкам)", "fk", True, ref="employees",
                  hint="Должен быть менеджер по закупкам (кладовщик)"),
            Field("invoice_number", "Номер накладной", required=True, nowrap=True),
            Field("received_on", "Дата поступления", "date", db_default=True,
                  hint="Пусто — сегодня; дата должна попадать в срок договора"),
            Field("status", "Статус", "choice", True, SUPPLY_STATUSES,
                  initial="В пути", db_default=True),
        ),
        extra=(("Сумма закупки, ₽",
                "(SELECT v.supply_sum FROM supply_settlements v WHERE v.supply_id = t.id)",
                "money"),
               ("Оплачено, ₽",
                "(SELECT v.paid_sum FROM supply_settlements v WHERE v.supply_id = t.id)",
                "money"),
               ("Осталось оплатить, ₽",
                "(SELECT v.left_sum FROM supply_settlements v WHERE v.supply_id = t.id)",
                "money")),
        order_by="t.received_on DESC, t.id DESC",
        children=(("supply_items", "supply_id"), ("supplier_payments", "supply_id")),
    ),
    Table(
        name="supply_items",
        title="Строки поставок",
        add_title="Новая строка поставки",
        about="Строки принятой поставки изменить нельзя.",
        label_sql="SELECT i.id, s.invoice_number || ': ' || p.name AS label "
                  "FROM supply_items i JOIN supplies s ON s.id = i.supply_id "
                  "JOIN products p ON p.id = i.product_id",
        fields=(
            Field("supply_id", "Поставка", "fk", True, ref="supplies"),
            Field("product_id", "Товар", "fk", True, ref="products"),
            Field("quantity", "Количество", "number", True),
            Field("purchase_price", "Закупочная цена, ₽", "money", True),
        ),
        extra=(("Сумма, ₽", "round(t.quantity * t.purchase_price, 2)", "money"),),
        order_by="t.supply_id DESC, t.id",
        parent="supply_id",
    ),
    Table(
        name="suppliers",
        title="Поставщики",
        add_title="Новый поставщик",
        about="У организации обязателен КПП, у индивидуального предпринимателя его нет.",
        label_sql="SELECT s.id, s.name AS label FROM suppliers s",
        fields=(
            Field("name", "Наименование", required=True),
            Field("inn", "ИНН", required=True, hint="10 цифр (организация) или 12 (ИП)", nowrap=True),
            Field("kpp", "КПП", hint="9 цифр"),
            Field("legal_address", "Юридический адрес", required=True),
            Field("contact_person", "Контактное лицо", required=True),
            Field("phone", "Телефон", required=True, hint=PHONE_HINT, nowrap=True),
        ),
        order_by="t.name",
        children=(("contracts", "supplier_id"),),
    ),
    Table(
        name="contracts",
        short_sql="SELECT c.id, c.number || ' · ' || s.name AS label FROM contracts c "
                  "JOIN suppliers s ON s.id = c.supplier_id",
        title="Договоры с поставщиками",
        add_title="Новый договор",
        about="У поставщика может быть много договоров: старые остаются в истории. "
              "В каждый день у поставщика действует не больше одного договора.",
        label_sql="SELECT c.id, c.number || ' · ' || s.name || ' (с ' || "
                  "to_char(c.signed_on, 'DD.MM.YYYY') || ')' AS label "
                  "FROM contracts c JOIN suppliers s ON s.id = c.supplier_id",
        fields=(
            Field("supplier_id", "Поставщик", "fk", True, ref="suppliers"),
            Field("number", "Номер договора", required=True, nowrap=True),
            Field("signed_on", "Дата заключения", "date", db_default=True, hint="Пусто — сегодня"),
            Field("valid_until", "Действует до", "date", hint="Пусто — договор бессрочный"),
        ),
        extra=(("Поставлено, ₽",
                "(SELECT v.delivered_sum FROM contract_settlements v WHERE v.contract_id = t.id)",
                "money"),
               ("Оплачено, ₽",
                "(SELECT v.paid_sum FROM contract_settlements v WHERE v.contract_id = t.id)",
                "money"),
               ("Сальдо, ₽",
                "(SELECT v.balance_sum FROM contract_settlements v WHERE v.contract_id = t.id)",
                "money")),
        order_by="t.supplier_id, t.signed_on DESC",
        parent="supplier_id",
    ),
    Table(
        name="supplier_payments",
        title="Оплаты поставщикам",
        add_title="Новая оплата поставщику",
        about="Каждая оплата относится к одной поставке и не может превышать её стоимость. "
              "По поставкам и оплатам считаются взаиморасчёты с поставщиками.",
        label_sql="SELECT p.id, p.payment_number || ' от ' || to_char(p.paid_on, 'DD.MM.YYYY') "
                  "AS label FROM supplier_payments p",
        fields=(
            Field("supply_id", "Поставка", "fk", True, ref="supplies"),
            Field("payment_number", "Номер платёжного документа", required=True, nowrap=True),
            Field("paid_on", "Дата оплаты", "date", db_default=True, hint="Пусто — сегодня"),
            Field("amount", "Сумма, ₽", "money", True),
            Field("method", "Способ оплаты", "choice", True, SUPPLIER_PAYMENT_METHODS,
                  initial="безналичные", db_default=True),
        ),
        order_by="t.paid_on DESC, t.id DESC",
        parent="supply_id",
    ),
    Table(
        name="stock_notifications",
        title="Уведомления об остатках",
        add_title="Новое уведомление",
        about="База создаёт уведомление, когда остаток опускается до минимального.",
        label_sql="SELECT n.id, p.name || ' (' || to_char(n.created_at, 'DD.MM.YYYY') "
                  "|| ')' AS label FROM stock_notifications n "
                  "JOIN products p ON p.id = n.product_id",
        fields=(
            Field("product_id", "Товар", "fk", True, ref="products"),
            Field("created_at", "Создано", "datetime", db_default=True,
                  hint="Пусто — текущее время"),
            Field("stock_left", "Остаток в этот момент", "number", True),
            Field("is_processed", "Обработано", "bool", initial=False),
        ),
        order_by="t.is_processed, t.created_at DESC, t.id DESC",
    ),
    # ---------------------------------------------- персонал и торговые точки
    Table(
        name="employees",
        short_sql="SELECT e.id, e.last_name || ' ' || left(e.first_name, 1) || '.' || COALESCE(' ' || left(e.middle_name, 1) || '.', '') AS label FROM employees e",
        title="Сотрудники",
        add_title="Новый сотрудник",
        about="На дату приёма сотруднику должно быть не меньше 18 лет.",
        label_sql="SELECT e.id, concat_ws(' ', e.last_name, e.first_name, e.middle_name) "
                  "|| ' (' || e.job_title || ')' AS label FROM employees e",
        fields=(
            Field("last_name", "Фамилия", required=True),
            Field("first_name", "Имя", required=True),
            Field("middle_name", "Отчество"),
            Field("job_title", "Должность", "choice", True, JOBS),
            Field("birth_date", "Дата рождения", "date", True),
            Field("phone", "Телефон", required=True, hint=PHONE_HINT, nowrap=True),
            Field("passport", "Паспорт", required=True, masked=True,
                  hint="Серия и номер: 1234 567890"),
            Field("hired_on", "Дата приёма", "date", db_default=True, hint="Пусто — сегодня"),
        ),
        order_by="t.last_name, t.first_name",
    ),
    Table(
        name="shifts",
        short_sql="SELECT h.id, e.last_name || ' ' || left(e.first_name, 1) || '. · ' || to_char(h.opened_at, 'DD.MM.YY HH24:MI') AS label FROM shifts h JOIN employees e ON e.id = h.employee_id",
        title="Кассовые смены",
        add_title="Новая смена",
        about="Смена длится не более 24 часов. Сотрудник и касса не могут быть "
              "заняты в двух сменах одновременно.",
        label_sql="SELECT h.id, e.last_name || ' ' || left(e.first_name, 1) || '. · ' "
                  "|| r.zone || ' · ' || to_char(h.opened_at, 'DD.MM.YYYY HH24:MI') AS label "
                  "FROM shifts h JOIN employees e ON e.id = h.employee_id "
                  "JOIN cash_registers r ON r.id = h.cash_register_id",
        fields=(
            Field("employee_id", "Сотрудник", "fk", True, ref="employees"),
            Field("cash_register_id", "Касса", "fk", True, ref="cash_registers"),
            Field("opened_at", "Открыта", "datetime", db_default=True,
                  hint="Пусто — текущее время"),
            Field("closed_at", "Закрыта", "datetime", hint="Пусто — смена ещё открыта"),
        ),
        order_by="t.opened_at DESC",
    ),
    Table(
        name="cash_registers",
        title="Кассы (ККТ)",
        add_title="Новая касса",
        about="Кассовая зона и номер контрольно-кассовой техники в торговой точке.",
        label_sql="SELECT r.id, s.name || ' — ' || r.zone AS label "
                  "FROM cash_registers r JOIN stores s ON s.id = r.store_id",
        fields=(
            Field("store_id", "Торговая точка", "fk", True, ref="stores"),
            Field("zone", "Кассовая зона", required=True),
            Field("kkt_number", "Номер ККТ", required=True, hint="10–20 цифр", nowrap=True),
        ),
    ),
    Table(
        name="stores",
        title="Торговые точки",
        add_title="Новая торговая точка",
        about="Реквизиты, которые печатаются в шапке чека.",
        label_sql="SELECT s.id, s.name || ', ' || s.address AS label FROM stores s",
        fields=(
            Field("name", "Название", required=True),
            Field("address", "Адрес", required=True),
            Field("inn", "ИНН", required=True, hint="10 или 12 цифр", nowrap=True),
        ),
    ),
)

TABLES = {t.name: t for t in _TABLES}

GROUPS = (
    ("Продажи", ("orders", "order_items", "clients", "discount_cards", "loyalty_levels",
                 "promotions")),
    ("Склад и закупки", ("products", "categories", "supplies", "supply_items",
                         "supplier_payments", "contracts", "suppliers", "stock_notifications")),
    ("Персонал и точки", ("employees", "shifts", "cash_registers", "stores")),
)
