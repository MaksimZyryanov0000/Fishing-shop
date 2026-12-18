"""Веб-приложение «Рыболовный магазин»: учёт склада и продаж.

Запуск:  flask --app app run      или      python app.py
"""
import os
import secrets
from datetime import date, datetime
from decimal import Decimal

import psycopg
from flask import (Flask, abort, flash, redirect, render_template, request,
                   session, url_for)

from db import DatabaseUnavailable, connect
from db_errors import explain
from tables import GROUPS, TABLES

app = Flask(__name__)
app.config["SECRET_KEY"] = os.environ.get("SECRET_KEY") or secrets.token_hex(32)


# ------------------------------------------------------------ вспомогательное

def get_table(name):
    table = TABLES.get(name)
    if table is None:
        abort(404)
    return table


def show(value, kind="text"):
    """Значение из базы -> текст на экране."""
    if value is None or value == "":
        return "—"
    if isinstance(value, bool):
        return "да" if value else "нет"
    if isinstance(value, datetime):
        return value.strftime("%d.%m.%Y %H:%M")
    if isinstance(value, date):
        return value.strftime("%d.%m.%Y")
    if kind == "money" and isinstance(value, (Decimal, int)):
        return f"{value:,.2f}".replace(",", " ").replace(".", ",")
    if isinstance(value, Decimal):
        return format(value.normalize(), "f").replace(".", ",")
    return str(value)


def mask(value):
    """Паспорт в списке показываем не целиком."""
    return "•••• ••" + value[-4:] if value else "—"


STATUS_CLASSES = {"Новый": "new", "Оплачен": "paid", "Собирается": "work",
                  "Готов к выдаче": "ready", "Выдан": "done", "Отменён": "cancel",
                  "В пути": "work", "Принято": "done", "Расхождения": "cancel"}


def status_class(value):
    return STATUS_CLASSES.get(value, "new")


def to_input(value, kind="text"):
    """Значение из базы -> значение поля формы."""
    if value is None:
        return ""
    if isinstance(value, bool):
        return value
    if isinstance(value, datetime):
        return value.strftime("%Y-%m-%dT%H:%M:%S")
    if isinstance(value, date):
        return value.isoformat()
    if isinstance(value, Decimal):
        return f"{value:.2f}" if kind == "money" else format(value.normalize(), "f")
    return str(value)


def read_form(table):
    """Поля формы -> значения для запроса. Пустое поле означает NULL."""
    values = {}
    for field in table.fields:
        if field.type == "bool":
            values[field.name] = field.name in request.form
            continue
        text = request.form.get(field.name, "").strip()
        if field.type in ("number", "money"):
            text = text.replace(",", ".").replace(" ", "").replace(" ", "")
        values[field.name] = text or None
    return values


def for_form(values):
    """Введённые значения обратно в форму (None -> пустая строка)."""
    return {key: "" if value is None else value for key, value in values.items()}


def list_query(table, where="", extra_params=(), search=""):
    """SELECT для списка: вместо номеров связанных записей — их названия."""
    columns, joins = ["t.*"], []
    for number, field in enumerate(f for f in table.fields if f.type == "fk"):
        alias = f"ref{number}"
        ref = TABLES[field.ref]
        joins.append(f"LEFT JOIN ({ref.short_sql or ref.label_sql}) AS {alias} "
                     f"ON {alias}.id = t.{field.name}")
        columns.append(f"{alias}.label AS {field.name}__label")
    for number, (_, sql, _) in enumerate(table.extra):
        columns.append(f"{sql} AS extra{number}")
    query = (f"SELECT {', '.join(columns)} FROM {table.name} AS t "
             f"{' '.join(joins)} {where} ORDER BY {table.order_by}")
    params = list(extra_params)
    if search:
        searchable = []
        for field in table.fields:
            if field.masked or field.type == "bool":
                continue
            suffix = "__label" if field.type == "fk" else ""
            searchable.append(f"q.{field.name}{suffix}::text")
        searchable += [f"q.extra{n}::text" for n in range(len(table.extra))]
        query = (f"SELECT * FROM ({query}) AS q "
                 f"WHERE concat_ws(' ', {', '.join(searchable)}) ILIKE %s")
        escaped = search.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        params.append(f"%{escaped}%")
    return query, params or None


def fk_options(conn, table):
    """Варианты для выпадающих списков внешних ключей."""
    options = {}
    for field in table.fields:
        if field.type == "fk":
            ref = TABLES[field.ref]
            options[field.name] = conn.execute(
                f"SELECT * FROM ({ref.label_sql}) AS x ORDER BY label").fetchall()
    return options


def fetch_row(conn, table, row_id):
    row = conn.execute(f"SELECT * FROM {table.name} WHERE id = %s", (row_id,)).fetchone()
    if row is None:
        abort(404)
    return row


def child_blocks(conn, table, row_id):
    """Строки документа (чека или поставки) для страницы документа."""
    blocks = []
    for child_name, key in table.children:
        child = TABLES[child_name]
        query, params = list_query(child, f"WHERE t.{key} = %s", (row_id,))
        blocks.append({"table": child, "key": key,
                       "rows": conn.execute(query, params).fetchall()})
    return blocks


def parent_url(table, parent_id):
    """Страница документа, из которой пришли к строке (или список таблицы)."""
    if table.parent and request.args.get("from_parent") and parent_id:
        field = table.field(table.parent)
        return url_for("edit_row", name=field.ref, row_id=parent_id)
    return url_for("list_rows", name=table.name)


def render_form(table, values, row_id=None, error=None):
    with connect() as conn:
        options = fk_options(conn, table)
        blocks = child_blocks(conn, table, row_id) if row_id and table.children else []
        label, summary = None, None
        if row_id:
            label = conn.execute(f"SELECT label FROM ({table.label_sql}) AS x WHERE id = %s",
                                 (row_id,)).fetchone()["label"]
        if row_id and table.name == "orders":
            summary = conn.execute("SELECT * FROM order_totals WHERE order_id = %s",
                                   (row_id,)).fetchone()
    parent_id = values.get(table.parent) if table.parent else None
    return render_template("form.html", table=table, values=values, row_id=row_id,
                           options=options, blocks=blocks, summary=summary, error=error, label=label,
                           cancel_url=parent_url(table, parent_id))


# ---------------------------------------------------------- защита и шаблоны

def csrf_token():
    if "csrf_token" not in session:
        session["csrf_token"] = secrets.token_hex(16)
    return session["csrf_token"]


@app.before_request
def check_csrf():
    if request.method == "POST":
        expected = session.get("csrf_token", "")
        received = request.form.get("csrf_token", "")
        if not expected or not secrets.compare_digest(expected.encode(), received.encode()):
            abort(400, "Форма устарела. Вернитесь назад и обновите страницу.")


app.jinja_env.globals.update(csrf_token=csrf_token, TABLES=TABLES, GROUPS=GROUPS)
app.jinja_env.filters.update(show=show, mask=mask, status_class=status_class)


# ------------------------------------------------------------------- страницы

@app.route("/")
def index():
    with connect() as conn:
        counts = {name: conn.execute(f"SELECT count(*) AS n FROM {name}").fetchone()["n"]
                  for name in TABLES}
        alerts = conn.execute(
            "SELECT p.id, p.article, p.name, p.unit, p.stock_qty, p.min_stock "
            "FROM stock_notifications n JOIN products p ON p.id = n.product_id "
            "WHERE NOT n.is_processed ORDER BY p.name").fetchall()
        recent = conn.execute(
            "SELECT o.id, o.receipt_number, o.created_at, o.kind, o.status, v.total_sum "
            "FROM orders o JOIN order_totals v ON v.order_id = o.id "
            "ORDER BY o.created_at DESC, o.id DESC LIMIT 5").fetchall()
    return render_template("index.html", counts=counts, alerts=alerts, recent=recent)


@app.route("/<name>/")
def list_rows(name):
    table = get_table(name)
    search = request.args.get("q", "").strip()
    query, params = list_query(table, search=search)
    with connect() as conn:
        rows = conn.execute(query, params).fetchall()
    return render_template("list.html", table=table, rows=rows, search=search)


@app.route("/<name>/new", methods=["GET", "POST"])
def new_row(name):
    table = get_table(name)
    if request.method == "GET":
        values = {f.name: "" if f.initial is None else f.initial for f in table.fields}
        for field in table.fields:             # ссылка, переданная в адресе
            if field.type == "fk" and field.name in request.args:
                values[field.name] = request.args[field.name]
        return render_form(table, values)

    values = read_form(table)
    used = [f.name for f in table.fields if not (values[f.name] is None and f.db_default)]
    query = (f"INSERT INTO {table.name} ({', '.join(used)}) "
             f"VALUES ({', '.join(['%s'] * len(used))}) RETURNING id")
    try:
        with connect() as conn:
            row_id = conn.execute(query, [values[c] for c in used]).fetchone()["id"]
    except psycopg.Error as exc:
        return render_form(table, for_form(values), error=explain(exc, table, TABLES)), 400
    flash("Запись добавлена.")
    if table.parent and request.args.get("from_parent"):
        return redirect(parent_url(table, values[table.parent]))
    if table.children:                         # к новому документу — добавлять строки
        return redirect(url_for("edit_row", name=table.name, row_id=row_id))
    return redirect(url_for("list_rows", name=table.name))


@app.route("/<name>/<int:row_id>/edit", methods=["GET", "POST"])
def edit_row(name, row_id):
    table = get_table(name)
    with connect() as conn:
        row = fetch_row(conn, table, row_id)
    if request.method == "GET":
        values = {f.name: to_input(row[f.name], f.type) for f in table.fields}
        return render_form(table, values, row_id)

    values = read_form(table)
    assignments = ", ".join(f"{f.name} = %s" for f in table.fields)
    query = f"UPDATE {table.name} SET {assignments} WHERE id = %s"
    try:
        with connect() as conn:
            conn.execute(query, [values[f.name] for f in table.fields] + [row_id])
    except psycopg.Error as exc:
        return render_form(table, for_form(values), row_id,
                           explain(exc, table, TABLES)), 400
    flash("Изменения сохранены.")
    if table.parent and request.args.get("from_parent"):
        return redirect(parent_url(table, values[table.parent]))
    return redirect(url_for("list_rows", name=table.name))


@app.route("/<name>/<int:row_id>/delete", methods=["GET", "POST"])
def delete_row(name, row_id):
    table = get_table(name)
    error, status = None, 200
    with connect() as conn:
        row = fetch_row(conn, table, row_id)
        label = conn.execute(
            f"SELECT label FROM ({table.label_sql}) AS x WHERE id = %s",
            (row_id,)).fetchone()["label"]
    back_url = parent_url(table, row[table.parent] if table.parent else None)
    if request.method == "POST":
        try:
            with connect() as conn:
                conn.execute(f"DELETE FROM {table.name} WHERE id = %s", (row_id,))
        except psycopg.Error as exc:
            error, status = explain(exc, table, TABLES, deleting=True), 400
        else:
            flash("Запись удалена.")
            return redirect(back_url)
    return render_template("delete.html", table=table, row_id=row_id, label=label,
                           error=error, back_url=back_url), status


@app.route("/orders/<int:row_id>/receipt")
def receipt(row_id):
    """Печатная форма — исходный документ, собранный из таблиц базы."""
    with connect() as conn:
        head = conn.execute(
            "SELECT o.*, s.name AS store_name, s.address, s.inn, r.kkt_number, r.zone, "
            "       concat_ws(' ', e.last_name, e.first_name, e.middle_name) AS cashier, "
            "       concat_ws(' ', c.last_name, c.first_name, c.middle_name) AS buyer, "
            "       dc.card_number, b.purchases_total, b.level_name, "
            "       b.discount_percent AS card_discount_percent, "
            "       v.gross_sum, v.discount_sum, v.total_sum, v.vat_sum, "
            "       src.receipt_number AS source_number "
            "FROM orders o "
            "JOIN shifts h         ON h.id = o.shift_id "
            "JOIN employees e      ON e.id = h.employee_id "
            "JOIN cash_registers r ON r.id = h.cash_register_id "
            "JOIN stores s         ON s.id = r.store_id "
            "JOIN order_totals v   ON v.order_id = o.id "
            "LEFT JOIN clients c         ON c.id = o.client_id "
            "LEFT JOIN discount_cards dc ON dc.client_id = c.id AND dc.status = 'Активна' "
            "LEFT JOIN card_balances b    ON b.card_id = dc.id "
            "LEFT JOIN orders src        ON src.id = o.original_order_id "
            "WHERE o.id = %s", (row_id,)).fetchone()
        if head is None:
            abort(404)
        lines = conn.execute(
            "SELECT p.article, p.name, p.unit, i.quantity, i.unit_price, "
            "       i.discount_percent, "
            "       line_total(i.quantity, i.unit_price, i.discount_percent) AS total "
            "FROM order_items i JOIN products p ON p.id = i.product_id "
            "WHERE i.order_id = %s ORDER BY i.id", (row_id,)).fetchall()
    return render_template("receipt.html", head=head, lines=lines)


@app.route("/settlements/")
def settlements():
    """Взаиморасчёты с поставщиками: по договорам и по поставкам (для директора)."""
    with connect() as conn:
        contracts = conn.execute(
            "SELECT c.id, s.name AS supplier, c.number, c.signed_on, c.valid_until, "
            "       v.delivered_sum, v.paid_sum, v.balance_sum "
            "FROM contract_settlements v "
            "JOIN contracts c  ON c.id = v.contract_id "
            "JOIN suppliers s  ON s.id = v.supplier_id "
            "ORDER BY s.name, c.signed_on DESC").fetchall()
        supplies = conn.execute(
            "SELECT v.supply_id, s.name AS supplier, c.number AS contract, v.invoice_number, "
            "       v.received_on, v.status, v.supply_sum, v.paid_sum, v.left_sum "
            "FROM supply_settlements v "
            "JOIN contracts c ON c.id = v.contract_id "
            "JOIN suppliers s ON s.id = v.supplier_id "
            "ORDER BY s.name, v.received_on DESC, v.supply_id DESC").fetchall()
        totals = conn.execute(
            "SELECT COALESCE(SUM(delivered_sum), 0) AS delivered_sum, "
            "       COALESCE(SUM(paid_sum), 0) AS paid_sum, "
            "       COALESCE(SUM(balance_sum), 0) AS balance_sum "
            "FROM contract_settlements").fetchone()
    return render_template("settlements.html", contracts=contracts, supplies=supplies,
                           totals=totals)


# ------------------------------------------------------------ страницы ошибок

@app.errorhandler(DatabaseUnavailable)
def database_unavailable(exc):
    return render_template(
        "message.html", title="Нет связи с базой данных",
        text="Проверьте, что PostgreSQL запущен, база fishing_shop создана, а строка "
             "подключения DATABASE_URL в файле .env указана верно.",
        detail=str(exc)), 503


@app.errorhandler(psycopg.Error)
def database_error(exc):
    text = "Не удалось выполнить запрос к базе данных."
    if getattr(exc, "sqlstate", None) in ("42P01", "42703", "42883"):
        text = ("Похоже, таблицы ещё не созданы или их структура устарела. "
                "Выполните файл sql/create_database.sql (см. README).")
    return render_template("message.html", title="Ошибка базы данных", text=text,
                           detail=str(exc).strip()), 500


@app.errorhandler(404)
def not_found(exc):
    return render_template("message.html", title="Страница не найдена",
                           text="Такой страницы или записи нет.", detail=""), 404


@app.errorhandler(400)
def bad_request(exc):
    return render_template("message.html", title="Запрос не принят",
                           text=exc.description, detail=""), 400


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=int(os.environ.get("PORT", 5000)))
