package com.haruchip.config;

import com.haruchip.global.config.HaruchipMariaDbDialect;
import org.hibernate.type.SqlTypes;
import org.junit.jupiter.api.Test;
import java.sql.Types;
import static org.assertj.core.api.Assertions.assertThat;

class HaruchipMariaDbDialectTest {
    @Test
    void acceptsMariaDbJsonAliasOnly() {
        var dialect = new HaruchipMariaDbDialect();
        assertThat(dialect.equivalentTypes(SqlTypes.JSON, Types.LONGVARCHAR)).isTrue();
        assertThat(dialect.equivalentTypes(Types.LONGVARCHAR, SqlTypes.JSON)).isTrue();
        assertThat(dialect.equivalentTypes(SqlTypes.JSON, Types.VARCHAR)).isFalse();
        assertThat(dialect.equivalentTypes(SqlTypes.JSON, Types.BIGINT)).isFalse();
    }
}
