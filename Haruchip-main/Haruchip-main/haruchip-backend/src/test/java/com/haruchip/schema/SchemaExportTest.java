package com.haruchip.schema;

import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;

/**
 * MariaDB 용 DDL 을 build/generated-schema.sql 로 뽑는다 (DB 접속 없이 MariaDB 11 방언 기준).
 * 실행: ./gradlew exportSchema  → 결과를 검토 후 docs/schema.sql 로 복사
 */
@Tag("schema")
@SpringBootTest(properties = {
        "spring.jpa.hibernate.ddl-auto=none",
        "spring.jpa.database-platform=org.hibernate.dialect.MariaDBDialect",
        "spring.jpa.properties.hibernate.boot.allow_jdbc_metadata_access=false",
        "spring.jpa.properties.jakarta.persistence.database-product-name=MariaDB",
        "spring.jpa.properties.jakarta.persistence.database-major-version=11",
        "spring.jpa.properties.jakarta.persistence.database-minor-version=4",
        "spring.jpa.properties.hibernate.hbm2ddl.delimiter=;",
        "spring.jpa.properties.hibernate.format_sql=true",
        "spring.jpa.properties.hibernate.dialect.table_type=InnoDB",
        "spring.jpa.properties.jakarta.persistence.schema-generation.scripts.action=create",
        "spring.jpa.properties.jakarta.persistence.schema-generation.scripts.create-target=build/generated-schema.sql"
})
class SchemaExportTest {

    @Test
    void export() {
        // 컨텍스트 기동 시 Hibernate 가 스크립트를 생성한다.
    }
}
