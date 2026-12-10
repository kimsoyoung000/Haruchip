package com.haruchip.global.config;

import org.hibernate.dialect.MariaDBDialect;
import org.hibernate.type.SqlTypes;
import java.sql.Types;

/** MariaDB JSON은 실제로 LONGTEXT + JSON_VALID 제약이며 JDBC가 LONGVARCHAR로 보고한다. */
public class HaruchipMariaDbDialect extends MariaDBDialect {
    @Override
    public boolean equivalentTypes(int a, int b) {
        return super.equivalentTypes(a, b)
                || (a == SqlTypes.JSON && b == Types.LONGVARCHAR)
                || (b == SqlTypes.JSON && a == Types.LONGVARCHAR);
    }
}
