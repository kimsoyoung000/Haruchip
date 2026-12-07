#!/bin/bash
(
set -euo pipefail
app_hex=$(printf '%s' "$APP_DB_PASSWORD" | od -An -v -tx1 | tr -d ' \n')
migration_hex=$(printf '%s' "$MIGRATION_DB_PASSWORD" | od -An -v -tx1 | tr -d ' \n')
docker_process_sql --database=haruchip <<SQL
SET @app_password = CONVERT(0x${app_hex} USING utf8mb4);
SET @migration_password = CONVERT(0x${migration_hex} USING utf8mb4);
SET @statement = CONCAT('CREATE USER ''haruchip_app''@''%'' IDENTIFIED BY ', QUOTE(@app_password));
PREPARE account_statement FROM @statement;
EXECUTE account_statement;
DEALLOCATE PREPARE account_statement;
SET @statement = CONCAT('CREATE USER ''haruchip_migrate''@''%'' IDENTIFIED BY ', QUOTE(@migration_password));
PREPARE account_statement FROM @statement;
EXECUTE account_statement;
DEALLOCATE PREPARE account_statement;
GRANT SELECT, INSERT, UPDATE, DELETE ON haruchip.* TO 'haruchip_app'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES ON haruchip.* TO 'haruchip_migrate'@'%';
SQL
unset app_hex migration_hex
)
