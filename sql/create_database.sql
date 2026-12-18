-- Создаёт базу fishing_shop с нуля: структура + учебные данные.
-- Запуск (из корня репозитория):
--   psql -h localhost -p 5432 -U postgres -d postgres -f sql/create_database.sql
-- ВНИМАНИЕ: повторный запуск удаляет базу fishing_shop и собирает её заново.
\set ON_ERROR_STOP on
SET client_encoding TO 'UTF8';

DROP DATABASE IF EXISTS fishing_shop;
CREATE DATABASE fishing_shop TEMPLATE template0 ENCODING 'UTF8';

\connect fishing_shop
\ir schema.sql
\ir data.sql
\echo 'OK: database fishing_shop is ready'
