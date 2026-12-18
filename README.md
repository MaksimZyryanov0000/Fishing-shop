# Рыболовный магазин: учёт склада и продаж

Учебный проект по дисциплине «Базы данных» (ТюмГУ, Школа компьютерных наук).
База данных PostgreSQL (18 таблиц, 12 доменов, триггеры и хранимая
процедура) и веб-приложение на Python и Flask: по каждой таблице есть
список, добавление, изменение и удаление. Если база отвергает запись,
приложение показывает ошибку и ничего не сохраняет.

![Главная страница](docs/screenshot_main.png)

## Подключение к базе

PostgreSQL 14 или новее (проверено на 16).

| Параметр     | Значение                                |
| ------------ | --------------------------------------- |
| Хост         | `localhost`                             |
| Порт         | `5432`                                  |
| База         | `fishing_shop` (кодировка UTF-8)        |
| Пользователь | `postgres`                              |
| Пароль       | тот, что задан при установке PostgreSQL |

Строка подключения:

```
postgresql://postgres:ПАРОЛЬ@localhost:5432/fishing_shop
```

Приложение берёт её из переменной окружения `DATABASE_URL` или из файла
`.env` в корне проекта (образец — `.env.example`). Если в пароле есть
символы `@ : / # %`, их нужно закодировать (например, `@` → `%40`).
Саму базу `fishing_shop` создаёт скрипт из следующего раздела.

## Как создать таблицы

Файл `sql/create_database.sql` создаёт базу `fishing_shop` и по очереди
выполняет `sql/schema.sql` (домены, 18 таблиц, функции, триггеры,
представления) и `sql/data.sql` (учебные данные). Его запускают из корня
репозитория, подключившись к служебной базе `postgres`:

```
psql -h localhost -p 5432 -U postgres -d postgres -f sql/create_database.sql
```

Повторный запуск **удаляет** базу `fishing_shop` и собирает её заново.
В конце psql печатает `OK: database fishing_shop is ready`.

Проверка ограничений — 20 команд, которые база обязана отвергнуть. Всё
выполняется в одной транзакции, в конце откат, данные не меняются:

```
psql -h localhost -p 5432 -U postgres -d fishing_shop -f sql/checks.sql
```

Если в приложении поиск «лещ» не находит «Лещ», значит база создана в
локали, которая не знает кириллицу. Добавьте к `CREATE DATABASE` в
`sql/create_database.sql` параметр `LOCALE 'ru_RU.UTF-8'` (Linux) и
создайте базу заново.

## Как запустить приложение

Нужен Python 3.10 или новее.

```
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env             # Windows: copy .env.example .env
```

Откройте `.env` и впишите свой пароль в `DATABASE_URL`. Затем:

```
python app.py
```

Приложение открывается по адресу http://127.0.0.1:5000 (порт меняется
переменной окружения `PORT`). Вместо `python app.py` можно запустить
`flask --app app run`. Если база недоступна, приложение покажет страницу
с подсказкой, а не упадёт с ошибкой.

## Что внутри

```
fishing-shop/
├── app.py                 маршруты Flask: список, добавление, изменение,
│                          удаление, печатная форма чека
├── db.py                  подключение к PostgreSQL (DATABASE_URL, .env)
├── db_errors.py           отказы базы -> понятные сообщения
├── tables.py              описание всех 18 таблиц для интерфейса
├── requirements.txt       зависимости Python
├── .env.example           образец настроек подключения
├── sql/
│   ├── create_database.sql   создаёт базу, запускает два файла ниже
│   ├── schema.sql            домены, таблицы, функции, триггеры, views
│   ├── data.sql              учебные данные
│   └── checks.sql            20 команд, которые база должна отвергнуть
├── templates/             страницы (Jinja2)
├── static/style.css       оформление
└── docs/                  диаграммы и снимки экрана
```

Диаграммы: [ER-модель](docs/er_diagram.png) и
[таблицы базы данных](docs/db_diagram.png).

Все люди, организации и адреса в учебных данных вымышленные.

## Если что-то не работает

- `psql` не найден (Windows) — добавьте в PATH папку
  `C:\Program Files\PostgreSQL\16\bin` или откройте «SQL Shell (psql)».
- `password authentication failed` — неверный пароль: в `DATABASE_URL`
  или при запуске `psql`.
- `Connection refused` или страница «база недоступна» — PostgreSQL не
  запущен или слушает другой порт; проверьте порт в `DATABASE_URL`.
- `could not open extension control file ... btree_gist` — не
  установлен пакет contrib (Linux: `postgresql-contrib`).
- `pip` не найден — запустите `python -m pip install -r requirements.txt`.
