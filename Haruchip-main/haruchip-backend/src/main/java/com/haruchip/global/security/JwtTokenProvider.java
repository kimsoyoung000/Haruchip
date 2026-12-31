package com.haruchip.global.security;

import com.haruchip.global.config.JwtProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.ExpiredJwtException;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.io.Decoders;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Component;

import javax.crypto.SecretKey;
import java.time.Clock;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;

/**
 * 하루칩 자체 Access 토큰(JWT, HS256) 발급/검증.
 *
 * <p>Refresh 토큰은 JWT 가 아니라 추측 불가능한 난수 문자열이며 DB 에 해시로 저장한다
 * ({@code RefreshTokenService}) — 탈취 시 서버에서 즉시 폐기할 수 있게 하기 위함.
 */
@Component
public class JwtTokenProvider {

    private static final String CLAIM_ROLE = "role";
    private static final String CLAIM_TYPE = "typ";
    private static final String CLAIM_TOKEN_VERSION = "tv";
    private static final String TYPE_ACCESS = "access";

    private final JwtProperties props;
    private final SecretKey key;
    private final Clock clock;
    private final com.haruchip.domain.user.repository.UserRepository users;

    public JwtTokenProvider(JwtProperties props, Clock clock, com.haruchip.domain.user.repository.UserRepository users) {
        this.props = props;
        this.users = users;
        byte[] keyBytes = Decoders.BASE64.decode(props.secret());
        if (keyBytes.length < 32) {
            throw new IllegalStateException("haruchip.jwt.secret 은 Base64 인코딩된 32바이트(256bit) 이상이어야 합니다.");
        }
        this.key = Keys.hmacShaKeyFor(keyBytes);
        this.clock = clock;
    }

    public String createAccessToken(Long userId, String role) {
        Instant now = clock.instant();
        var user = users.findById(userId).orElseThrow(() -> new BusinessException(ErrorCode.INVALID_TOKEN));
        return Jwts.builder()
                .id(UUID.randomUUID().toString())
                .issuer(props.issuer())
                .subject(user.getPublicId())
                .claim(CLAIM_TOKEN_VERSION, user.getTokenVersion())
                .claim(CLAIM_ROLE, role)
                .claim(CLAIM_TYPE, TYPE_ACCESS)
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(props.accessTokenTtl())))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    public long accessTokenTtlSeconds() {
        return props.accessTokenTtl().toSeconds();
    }

    /** 서명·만료·발급자·토큰 종류를 검증하고 사용자 정보를 돌려준다. */
    public AuthUser parseAccessToken(String token) {
        try {
            Claims claims = Jwts.parser()
                    .verifyWith(key)
                    .requireIssuer(props.issuer())
                    .clock(() -> Date.from(clock.instant()))
                    .build()
                    .parseSignedClaims(token)
                    .getPayload();
            if (!TYPE_ACCESS.equals(claims.get(CLAIM_TYPE, String.class))) {
                throw new BusinessException(ErrorCode.INVALID_TOKEN);
            }
            var user = users.findByPublicId(claims.getSubject()).orElseThrow(() -> new BusinessException(ErrorCode.INVALID_TOKEN));
            // 로그아웃으로 tokenVersion 이 올라갔다면 그 전에 발급된 access 토큰은 만료 전이어도 거부한다
            Integer tv = claims.get(CLAIM_TOKEN_VERSION, Integer.class);
            if (tv == null || tv != user.getTokenVersion()) throw new BusinessException(ErrorCode.INVALID_TOKEN);
            return new AuthUser(user.getId(), claims.get(CLAIM_ROLE, String.class));
        } catch (ExpiredJwtException e) {
            throw new BusinessException(ErrorCode.EXPIRED_TOKEN);
        } catch (JwtException | IllegalArgumentException e) {
            throw new BusinessException(ErrorCode.INVALID_TOKEN);
        }
    }
}
