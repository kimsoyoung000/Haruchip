package com.haruchip.domain.schedule.entity;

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
 * 통합 일정/D-Day — Flutter {@code UnifiedScheduleItem} (+ 원본 {@code PlanItem} 상세).
 *
 * <p>캘린더·대시보드가 공통으로 읽는 정규 필드는 컬럼으로, PlanItem 고유 필드
 * (reminder, kanbanStatus, priority, repeatConfig, calendarSync, examTimeline, photoUrl, isPredicted …)는
 * {@code detail} JSON 에 원형 보관한다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "schedule_items", indexes = {
        @Index(name = "idx_schedule_user_start", columnList = "user_id, start_at"),
        @Index(name = "idx_schedule_category", columnList = "category_id"),
        @Index(name = "idx_schedule_group", columnList = "group_id")
})
public class ScheduleItem extends ClientIdEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false, foreignKey = @ForeignKey(name = "fk_schedule_user"))
    private User user;

    /** 카테고리 인스턴스 ID (categories.id). 카테고리 없이 등록된 일정은 null */
    @Column(name = "category_id", length = 64)
    private String categoryId;

    @Column(nullable = false, length = 200)
    private String title;

    @Column(name = "start_at", nullable = false)
    private LocalDateTime startAt;

    @Column(name = "end_at", nullable = false)
    private LocalDateTime endAt;

    @Column(name = "is_all_day", nullable = false)
    private boolean allDay;

    @Column(name = "label_color_hex", nullable = false, length = 9)
    private String labelColorHex;

    /** 'none' | 'countdown' | 'countup' | 'anniversary' */
    @Column(name = "dday_type", nullable = false, length = 16)
    private String ddayType;

    /** 연결된 모임방 ID (group_rooms.id) */
    @Column(name = "group_id", length = 64)
    private String groupId;

    @Column(name = "is_common_group_event", nullable = false)
    private boolean commonGroupEvent;

    @Column(name = "category_key", nullable = false, length = 32)
    private String categoryKey;

    /** 'personal' | 'google' | 'naver' */
    @Column(nullable = false, length = 16)
    private String source;

    @Column(name = "fill_label_background", nullable = false)
    private boolean fillLabelBackground;

    /** 공개/비공개 (기본 비공개, CLAUDE.md §7-4) */
    @Column(name = "is_public", nullable = false)
    private boolean publicItem;

    @Column(name = "plan_item_id", length = 64)
    private String planItemId;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "json")
    private Map<String, Object> detail;

    @Column(name = "is_deleted", nullable = false)
    private boolean deleted;

    @Column(name = "deleted_at")
    private LocalDateTime deletedAt;

    @Builder
    private ScheduleItem(String id, User user, String categoryId, String title, LocalDateTime startAt,
                         LocalDateTime endAt, boolean allDay, String labelColorHex, String ddayType,
                         String groupId, boolean commonGroupEvent, String categoryKey, String source,
                         boolean fillLabelBackground, boolean publicItem, String planItemId,
                         Map<String, Object> detail) {
        super(id);
        this.user = user;
        this.categoryId = categoryId;
        this.title = title;
        this.startAt = startAt;
        this.endAt = (endAt == null || endAt.isBefore(startAt)) ? startAt : endAt;
        this.allDay = allDay;
        this.labelColorHex = labelColorHex == null ? "#FFE699" : labelColorHex;
        this.ddayType = ddayType == null ? "none" : ddayType;
        this.groupId = groupId;
        this.commonGroupEvent = commonGroupEvent;
        this.categoryKey = categoryKey == null ? "plan" : categoryKey;
        this.source = source == null ? "personal" : source;
        this.fillLabelBackground = fillLabelBackground;
        this.publicItem = publicItem;
        this.planItemId = planItemId;
        this.detail = detail;
    }

    /** 항목별 동기화 API — 앱 PlanItem 문서로 교체. 정규 컬럼은 조회용, 원본은 detail 에 그대로 보관 */
    public void replaceFromPlan(String categoryId, String title, LocalDateTime startAt, LocalDateTime endAt,
                                boolean allDay, String categoryKey, Map<String, Object> detail) {
        this.categoryId = categoryId;
        this.title = title;
        this.startAt = startAt;
        this.endAt = (endAt == null || endAt.isBefore(startAt)) ? startAt : endAt;
        this.allDay = allDay;
        this.categoryKey = categoryKey == null ? "plan" : categoryKey;
        this.planItemId = getId();
        this.detail = detail;
    }

    public void softDelete(LocalDateTime now) {
        this.deleted = true;
        this.deletedAt = now;
    }

    public void restore() {
        this.deleted = false;
        this.deletedAt = null;
    }
}
