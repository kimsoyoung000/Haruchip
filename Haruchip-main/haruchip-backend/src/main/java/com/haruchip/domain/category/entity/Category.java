package com.haruchip.domain.category.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.ClientIdEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.ForeignKey;
import jakarta.persistence.Index;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import lombok.AccessLevel;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.time.LocalDateTime;
import java.util.Map;

/**
 * 카테고리 인스턴스 — Flutter {@code CategoryModel} / Firestore {@code users/{uid}/categories/{categoryId}}.
 *
 * <p>동일 categoryKey 다중 인스턴스 허용(CLAUDE.md §5). 카테고리별로 형태가 제각각인 동적 데이터
 * (아기 프로필·반려동물·군대·여행 등 38종 metadata 키)는 스키마를 고정하지 않고 JSON 컬럼에 원형 그대로 보관한다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "categories", indexes = {
        @Index(name = "idx_categories_user", columnList = "user_id, is_deleted"),
        @Index(name = "idx_categories_user_key", columnList = "user_id, category_key")
})
public class Category extends ClientIdEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false, foreignKey = @ForeignKey(name = "fk_categories_user"))
    private User user;

    /** "exam" | "birthday" | "pet" | "plan" | "military" | "couple" | "baby" | "fandom" | "travel" | "wedding" | "hobby" | "group" … */
    @Column(name = "category_key", nullable = false, length = 64)
    private String categoryKey;

    @Column(nullable = false, length = 50)
    private String name;

    @Column(length = 64)
    private String icon;

    /** CategoryTypography.toJson() — fontFamily, textColor, fontSize, opacity, position */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private Map<String, Object> typography;

    /** CategoryBackground.toJson() — type, colorValues, imageUrl, decorations[] */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private Map<String, Object> background;

    /** 카테고리별 동적 메타데이터 (38종 키) */
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private Map<String, Object> metadata;

    /** 대시보드 카드 순서 (V4 sort_order) */
    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    @Column(name = "is_dashboard_hidden", nullable = false)
    private boolean dashboardHidden;

    @Column(name = "hidden_at")
    private LocalDateTime hiddenAt;

    @Column(name = "is_deleted", nullable = false)
    private boolean deleted;

    @Column(name = "deleted_at")
    private LocalDateTime deletedAt;

    @Builder
    private Category(String id, User user, String categoryKey, String name, String icon,
                     Map<String, Object> typography, Map<String, Object> background, Map<String, Object> metadata) {
        super(id);
        this.user = user;
        this.categoryKey = categoryKey;
        this.name = name;
        this.icon = icon;
        this.typography = typography;
        this.background = background;
        this.metadata = metadata;
    }

    public void update(String name, String icon, Map<String, Object> typography,
                       Map<String, Object> background, Map<String, Object> metadata) {
        if (name != null) this.name = name;
        if (icon != null) this.icon = icon;
        if (typography != null) this.typography = typography;
        if (background != null) this.background = background;
        if (metadata != null) this.metadata = metadata;
    }

    /** 항목별 동기화 API — 앱 문서 전체로 교체 (null 도 그대로 반영: 앱에서 지운 값은 서버에서도 지운다) */
    public void replace(String categoryKey, String name, String icon, Map<String, Object> typography,
                        Map<String, Object> background, Map<String, Object> metadata,
                        boolean dashboardHidden, LocalDateTime hiddenAt, boolean deleted, LocalDateTime deletedAt,
                        int sortOrder) {
        this.sortOrder = sortOrder;
        this.categoryKey = categoryKey;
        this.name = name;
        this.icon = icon;
        this.typography = typography;
        this.background = background;
        this.metadata = metadata;
        this.dashboardHidden = dashboardHidden;
        this.hiddenAt = dashboardHidden ? hiddenAt : null;
        this.deleted = deleted;
        this.deletedAt = deleted ? deletedAt : null;
    }

    public void hideFromDashboard(boolean hidden, LocalDateTime now) {
        this.dashboardHidden = hidden;
        this.hiddenAt = hidden ? now : null;
    }

    /** 휴지통 이동(30일 보관 후 영구삭제 — 실제 파기 배치는 정책 확정 후) */
    public void softDelete(LocalDateTime now) {
        this.deleted = true;
        this.deletedAt = now;
    }

    public void restore() {
        this.deleted = false;
        this.deletedAt = null;
    }
}
