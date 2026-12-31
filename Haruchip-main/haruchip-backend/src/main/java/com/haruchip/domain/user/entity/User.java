package com.haruchip.domain.user.entity;

import com.haruchip.global.common.BaseTimeEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import lombok.AccessLevel;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;

/**
 * 하루칩 회원 — Flutter {@code AppUser} + Firestore {@code users/{uid}} 문서 + {@code legalConsent} 맵을 통합.
 *
 * <ul>
 *   <li>자체 회원가입: provider=LOCAL, providerId=소문자 이메일, passwordHash=BCrypt</li>
 *   <li>소셜 로그인: provider=GOOGLE/KAKAO/NAVER, providerId=각 플랫폼의 고유 사용자 ID(sub)</li>
 *   <li>(nickname, tag) 는 전역 유니크 — '소영#7F2K' 같은 배틀태그 핸들</li>
 *   <li>legacyFirebaseUid: Firestore 데이터 이관 시 기존 문서와 매칭하기 위한 값</li>
 * </ul>
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "users",
        uniqueConstraints = {
                @UniqueConstraint(name = "uk_users_provider_pid", columnNames = {"provider", "provider_id"}),
                @UniqueConstraint(name = "uk_users_nickname_tag", columnNames = {"nickname", "tag"}),
                @UniqueConstraint(name = "uk_users_legacy_uid", columnNames = {"legacy_firebase_uid"}),
                @UniqueConstraint(name = "uk_users_public_id", columnNames = {"public_id"})
        },
        indexes = {
                @Index(name = "idx_users_email", columnList = "email"),
                @Index(name = "idx_users_nickname", columnList = "nickname")
        })
public class User extends BaseTimeEntity {

    public static final String DEFAULT_NICKNAME = "하루칩";
    public static final String DEFAULT_AVATAR_ICON = "simple_chick";

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "public_id", nullable = false, length = 36, updatable = false)
    private String publicId = java.util.UUID.randomUUID().toString();

    @Column(length = 255)
    private String email;

    /** Access Token 즉시 무효화용 — 로그아웃 때 1 증가하고 JWT 의 tv 클레임과 비교한다 (V10) */
    @Column(name = "token_version", nullable = false)
    private int tokenVersion = 0;

    @Column(name = "password_hash", length = 100)
    private String passwordHash;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(nullable = false, length = 16)
    private AuthProvider provider;

    @Column(name = "provider_id", nullable = false, length = 255)
    private String providerId;

    /** Apple 토큰 폐기를 위한 서버 전용 암호문. API 응답에는 포함하지 않는다. */
    @Column(name = "apple_refresh_ciphertext", length = 8192)
    private String appleRefreshCiphertext;

    public void storeAppleRefreshCiphertext(String ciphertext) {
        if (provider != AuthProvider.APPLE) throw new IllegalStateException("Not an Apple account");
        appleRefreshCiphertext = ciphertext;
    }

    @Column(nullable = false, length = 20)
    private String nickname;

    @Column(nullable = false, length = 4, columnDefinition = "char(4)")
    private String tag;

    @Column(name = "profile_image_url", length = 1024)
    private String profileImageUrl;

    @Column(name = "avatar_icon", nullable = false, length = 64)
    private String avatarIcon;

    @Enumerated(EnumType.STRING)

    @JdbcTypeCode(SqlTypes.VARCHAR) // DB ENUM 대신 VARCHAR — 값 추가 시 ALTER 불필요
    @Column(nullable = false, length = 16)
    private UserRole role;

    // ── 약관 동의 (Firestore users/{uid}.legalConsent) ──
    @Column(name = "service_terms_agreed", nullable = false)
    private boolean serviceTermsAgreed;

    @Column(name = "privacy_policy_agreed", nullable = false)
    private boolean privacyPolicyAgreed;

    @Column(name = "required_terms_agreed_at")
    private LocalDateTime requiredTermsAgreedAt;

    @Column(name = "marketing_agreed_at")
    private LocalDateTime marketingAgreedAt;

    // ── 상태 ──
    @Column(name = "last_login_at")
    private LocalDateTime lastLoginAt;

    @Column(name = "is_deleted", nullable = false)
    private boolean deleted;

    @Column(name = "deleted_at")
    private LocalDateTime deletedAt;

    /** 사용자가 닉네임을 직접 정했는지 — false 면 앱이 닉네임 설정 화면을 먼저 띄운다 */
    @Column(name = "nickname_confirmed", nullable = false)
    private boolean nicknameConfirmed;

    @Column(name = "legacy_firebase_uid", length = 128)
    private String legacyFirebaseUid;

    @Builder
    private User(String email, String passwordHash, AuthProvider provider, String providerId,
                 String nickname, String tag, String profileImageUrl, String avatarIcon,
                 String legacyFirebaseUid) {
        this.email = email;
        this.passwordHash = passwordHash;
        this.provider = provider;
        this.providerId = providerId;
        this.nickname = nickname;
        this.tag = tag;
        this.profileImageUrl = profileImageUrl;
        this.avatarIcon = (avatarIcon == null || avatarIcon.isBlank()) ? DEFAULT_AVATAR_ICON : avatarIcon;
        this.role = UserRole.USER;
        this.legacyFirebaseUid = legacyFirebaseUid;
    }

    public String fullHandle() {
        return nickname + "#" + tag;
    }

    public void bumpTokenVersion() {
        this.tokenVersion++;
    }

    /** 소셜 가입 때 이메일 동의가 없었다가 나중에 받은 경우 채워 넣는다 (이미 있으면 덮어쓰지 않음) */
    public void fillEmailIfMissing(String newEmail) {
        if ((email == null || email.isBlank()) && newEmail != null && !newEmail.isBlank()) {
            this.email = newEmail.strip().toLowerCase(java.util.Locale.ROOT);
        }
    }

    public void recordLogin(LocalDateTime now) {
        this.lastLoginAt = now;
    }

    public void changeNickname(String nickname, String tag) {
        this.nickname = nickname;
        this.tag = tag;
    }

    public void confirmNickname() {
        this.nicknameConfirmed = true;
    }

    public void changeProfileImage(String url) {
        this.profileImageUrl = (url == null || url.isBlank()) ? null : url;
    }

    public void changeAvatarIcon(String icon) {
        if (icon != null && !icon.isBlank()) this.avatarIcon = icon;
    }

    public void agreeTerms(boolean serviceTerms, boolean privacyPolicy, boolean marketing, LocalDateTime now) {
        this.serviceTermsAgreed = serviceTerms;
        this.privacyPolicyAgreed = privacyPolicy;
        if (serviceTerms && privacyPolicy && this.requiredTermsAgreedAt == null) {
            this.requiredTermsAgreedAt = now;
        }
        updateMarketing(marketing, now);
    }

    public void updateMarketing(boolean agreed, LocalDateTime now) {
        if (agreed) {
            if (this.marketingAgreedAt == null) this.marketingAgreedAt = now;
        } else {
            this.marketingAgreedAt = null;
        }
    }

    /**
     * 탈퇴 처리 중간 상태. 신규 탈퇴는 동일 트랜잭션에서 영구 삭제된다.
     * 기존 정책으로 이미 탈퇴한 계정도 배치 파기할 수 있도록 상태 필드를 유지한다.
     */
    public void withdraw(LocalDateTime now) {
        this.deleted = true;
        this.deletedAt = now;
        this.providerId = "withdrawn:" + id + ":" + now.toLocalDate();
        this.passwordHash = null;
    }
}
