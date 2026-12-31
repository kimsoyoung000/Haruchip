package com.haruchip.global.ratelimit;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.haruchip.global.config.RateLimitProperties;
import com.haruchip.global.error.ErrorCode;
import com.haruchip.global.error.ErrorResponse;
import com.haruchip.global.security.AuthUser;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.http.MediaType;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;

/**
 * 엔드포인트별 시도 횟수 제한 (보안 리뷰 H-2, M-2).
 * 비로그인 엔드포인트는 IP 기준, 로그인 엔드포인트는 사용자 기준. JWT 필터 뒤에서 동작한다.
 * IP 는 {@code request.getRemoteAddr()} 만 쓴다 — 프록시 뒤 배포 시 server.forward-headers-strategy 로
 * 신뢰 프록시가 넣은 값만 반영되게 한다 (L-1).
 */
@RequiredArgsConstructor
public class RateLimitFilter extends OncePerRequestFilter {

    private static final Duration MINUTE = Duration.ofMinutes(1);
    private static final Duration HOUR = Duration.ofHours(1);

    private final RateLimiter limiter;
    private final RateLimitProperties props;
    private final ObjectMapper objectMapper;

    private record Rule(String key, int limit, Duration window) {
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        if (!props.enabled()) {
            chain.doFilter(req, res);
            return;
        }
        Rule rule = ruleFor(req);
        Rule violated = null;
        if (rule != null && !limiter.tryAcquire(rule.key(), rule.limit(), rule.window())) violated = rule;
        if (violated == null) {
            // 이메일 열거 방지: IP·이메일 복합 키(같은 IP 가 같은 이메일을 반복 조회) + 이메일 단독 키(IP 를 바꿔가며 조회)
            for (Rule extra : compositeRules(req)) {
                if (!limiter.tryAcquire(extra.key(), extra.limit(), extra.window())) {
                    violated = extra;
                    break;
                }
            }
        }
        if (violated != null) {
            rule = violated;
            res.setStatus(429);
            res.setHeader("Retry-After", String.valueOf(limiter.retryAfterSeconds(rule.key(), rule.window())));
            res.setContentType(MediaType.APPLICATION_JSON_VALUE);
            res.setCharacterEncoding(StandardCharsets.UTF_8.name());
            objectMapper.writeValue(res.getWriter(), ErrorResponse.of(ErrorCode.TOO_MANY_REQUESTS));
            return;
        }
        chain.doFilter(req, res);
    }

    private java.util.List<Rule> compositeRules(HttpServletRequest req) {
        if ("GET".equals(req.getMethod()) && req.getRequestURI().equals("/api/auth/check-email")) {
            String email = String.valueOf(req.getParameter("email")).strip().toLowerCase(java.util.Locale.ROOT);
            if (email.length() > 254) email = email.substring(0, 254);
            return java.util.List.of(
                    new Rule("checkemail:ipemail:" + req.getRemoteAddr() + ":" + email, Math.max(5, props.checkEmailPerIp() / 4), MINUTE),
                    new Rule("checkemail:email:" + email, props.checkEmailPerIp() * 2, HOUR));
        }
        return java.util.List.of();
    }

    private Rule ruleFor(HttpServletRequest req) {
        String m = req.getMethod();
        String p = req.getRequestURI();
        String ip = req.getRemoteAddr();
        if ("POST".equals(m)) {
            if (p.equals("/api/auth/login")) return new Rule("login:ip:" + ip, props.loginPerIp(), MINUTE);
            if (p.equals("/api/auth/signup")) return new Rule("signup:ip:" + ip, props.signupPerIp(), HOUR);
            if (p.startsWith("/api/auth/social/") || p.startsWith("/api/v1/auth/login/"))
                return new Rule("social:ip:" + ip, props.socialPerIp(), MINUTE);
            if (p.equals("/api/auth/refresh") || p.equals("/api/v1/auth/refresh"))
                return new Rule("refresh:ip:" + ip, props.refreshPerIp(), MINUTE);
            Long user = currentUserId();
            if (user != null) {
                if (p.equals("/api/rooms/join") || (p.startsWith("/api/shared-rooms/") && p.endsWith("/join"))) {
                    return new Rule("join:user:" + user, props.joinPerUser(), MINUTE);
                }
                if (p.equals("/api/friends/requests")) {
                    return new Rule("friendreq:user:" + user, props.friendRequestPerUser(), HOUR);
                }
            }
        }
        if ("PUT".equals(m) && p.equals("/api/devices")) {
            Long user = currentUserId();
            if (user != null) return new Rule("device:user:" + user, props.devicePerUser(), HOUR);
        }
        if ("POST".equals(m) && currentUserId() != null && p.startsWith("/api/category-share-requests")) {
            return new Rule("csr:user:" + currentUserId(), props.categoryShareOpsPerUser(), MINUTE);
        }
        if ("GET".equals(m)) {
            if (p.equals("/api/auth/check-email")) return new Rule("checkemail:ip:" + ip, props.checkEmailPerIp(), MINUTE);
            if (p.equals("/api/users/search") || p.equals("/api/users/check-handle")
                    || p.equals("/api/v1/users/search") || p.equals("/api/v1/users/check-handle")) {
                Long user = currentUserId();
                if (user != null) return new Rule("search:user:" + user, props.searchPerUser(), MINUTE);
            }
        }
        return null;
    }

    private static Long currentUserId() {
        Authentication a = SecurityContextHolder.getContext().getAuthentication();
        return a != null && a.getPrincipal() instanceof AuthUser u ? u.id() : null;
    }
}
