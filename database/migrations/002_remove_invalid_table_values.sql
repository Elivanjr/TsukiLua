-- 002_remove_invalid_table_values.sql (SQLite)
-- Os SELECTs mostram os registros inválidos antes dos DELETEs, para o operador
-- conferir o que será removido.

SELECT 'media' AS record_type, id, title AS value FROM media WHERE title LIKE 'table:%';
SELECT 'tag' AS record_type, id, name AS value FROM tag WHERE name LIKE 'table:%';

DELETE FROM consumption_cycle    WHERE media_id IN (SELECT id FROM media WHERE title LIKE 'table:%');
DELETE FROM external_identifier  WHERE media_id IN (SELECT id FROM media WHERE title LIKE 'table:%');
DELETE FROM media_genre          WHERE media_id IN (SELECT id FROM media WHERE title LIKE 'table:%');
DELETE FROM media_tag            WHERE media_id IN (SELECT id FROM media WHERE title LIKE 'table:%');
DELETE FROM media                WHERE title LIKE 'table:%';
DELETE FROM media_tag            WHERE tag_id IN (SELECT id FROM tag WHERE name LIKE 'table:%');
DELETE FROM tag                  WHERE name LIKE 'table:%';

INSERT INTO schema_migrations (version) VALUES ('002_remove_invalid_table_values');
