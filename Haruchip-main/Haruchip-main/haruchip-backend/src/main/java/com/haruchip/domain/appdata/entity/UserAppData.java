package com.haruchip.domain.appdata.entity;

import com.haruchip.domain.user.entity.User;
import com.haruchip.global.common.BaseTimeEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.ForeignKey;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;

/**
 * Firestore {@code users/{uid}/appData/{key}} 의 1:1 대체.
 *
 * <p>Flutter {@code UserScopedLocalStore} 가 LocalStoreKeys(categories/plans/trash/couple/…) 단위로
 * JSON 문자열을 통째로 저장·동기화하는 구조를 그대로 받는다. 이 테이블 덕분에 클라이언트는
 * {@code UserDataRemote} 구현체만 Dio 로 바꾸면 UI 수정 없이 서버 저장으로 전환된다.
 * (도메인별 정규화 테이블 — categories, schedule_items 등 — 로의 분해는 이후 단계)
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "user_app_data",
        uniqueConstraints = @UniqueConstraint(name = "uk_app_data_user_key", columnNames = {"user_id", "data_key"}))
public class UserAppData extends BaseTimeEntity {

    /** Firestore 규칙과 동일: 문서 하나 900KiB 미만 */
    public static final int MAX_VALUE_LENGTH = 900 * 1024;

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id", nullable = false, foreignKey = @ForeignKey(name = "fk_app_data_user"))
    private User user;

    @Column(name = "data_key", nullable = false, length = 100)
    private String dataKey;

    @Column(name = "json_value", nullable = false, columnDefinition = "longtext")
    private String jsonValue;

    public UserAppData(User user, String dataKey, String jsonValue) {
        this.user = user;
        this.dataKey = dataKey;
        this.jsonValue = jsonValue;
    }

    public void updateValue(String jsonValue) {
        this.jsonValue = jsonValue;
    }
}
