package com.haruchip.domain.auth.entity;

import com.haruchip.domain.user.entity.AuthProvider;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import lombok.AccessLevel;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;

/**
 * 로그인/인증 이력 (감사 로그, OWASP §9-9).
 *
 * <ul>
 *   <li>성공·실패 모두 기록한다. 실패해도 남도록 별도 트랜잭션(REQUIRES_NEW)으로 저장.</li>
 *   <li>userId 는 FK 를 걸지 않는다 — 회원이 탈퇴/파기돼도 보안 감사 기록은 남아야 하므로.</li>
 *   <li>비밀번호·토큰은 절대 저장하지 않는다. 실패한 이메일은 마스킹(so****@gmail.com)해서만 저장.</li>
 * </ul>
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "login_histories", indexes = {
        @Index(name = "idx_login_hist_user_time", columnList = "user_id, created_at"),
        @Index(name = "idx_login_hist_ip_time", columnList = "ip_address, created_at")
})
public class LoginHistory {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    /** 실패(계정 미존재 등)면 null */
    @Column(name = "user_id")
    private Long userId;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(name = "event_type", nullable = false, length = 16)
    private LoginEventType eventType;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(length = 16)
    private AuthProvider provider;

    @Column(nullable = false)
    private boolean success;

    /** 신규 가입으로 이어진 로그인인지 */
    @Column(name = "new_user", nullable = false)
    private boolean newUser;

    /** 실패 시 ErrorCode.code (예: A002) */
    @Column(name = "failure_code", length = 8)
    private String failureCode;

    /** 실패 시 시도한 이메일(마스킹) */
    @Column(name = "masked_identifier", length = 255)
    private String maskedIdentifier;

    @Column(name = "ip_address", length = 45)
    private String ipAddress;

    @Column(name = "user_agent", length = 255)
    private String userAgent;

    @Column(name = "created_at", nullable = false)
    private LocalDateTime createdAt;

    @Builder
    private LoginHistory(Long userId, LoginEventType eventType, AuthProvider provider, boolean success,
                         boolean newUser, String failureCode, String maskedIdentifier,
                         String ipAddress, String userAgent, LocalDateTime createdAt) {
        this.userId = userId;
        this.eventType = eventType;
        this.provider = provider;
        this.success = success;
        this.newUser = newUser;
        this.failureCode = failureCode;
        this.maskedIdentifier = maskedIdentifier;
        this.ipAddress = ipAddress;
        this.userAgent = userAgent == null ? null : userAgent.substring(0, Math.min(255, userAgent.length()));
        this.createdAt = createdAt;
    }
}
