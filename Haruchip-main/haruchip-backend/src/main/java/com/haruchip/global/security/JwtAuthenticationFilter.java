package com.haruchip.global.security;

import com.haruchip.global.error.BusinessException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpHeaders;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.List;

/**
 * {@code Authorization: Bearer <accessToken>} 헤더를 읽어 SecurityContext 에 사용자를 넣는다.
 * 토큰이 잘못됐으면 예외 코드를 request attribute 에 남겨 EntryPoint 가 401 본문에 쓰게 한다.
 */
@RequiredArgsConstructor
public class JwtAuthenticationFilter extends OncePerRequestFilter {

    public static final String AUTH_ERROR_ATTR = "haruchip.authError";
    private static final String BEARER = "Bearer ";

    private final JwtTokenProvider tokenProvider;
    private final ActiveUserChecker activeUserChecker;

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (header != null && header.startsWith(BEARER)) {
            String token = header.substring(BEARER.length()).trim();
            try {
                AuthUser user = tokenProvider.parseAccessToken(token);
                // 탈퇴한 사용자의 남은 access 토큰은 만료 전이라도 즉시 거부 (보안 리뷰 M-1)
                if (!activeUserChecker.isActive(user.id())) {
                    throw new BusinessException(com.haruchip.global.error.ErrorCode.WITHDRAWN_USER);
                }
                var auth = new UsernamePasswordAuthenticationToken(
                        user, null, List.of(new SimpleGrantedAuthority("ROLE_" + user.role())));
                SecurityContextHolder.getContext().setAuthentication(auth);
            } catch (BusinessException e) {
                SecurityContextHolder.clearContext();
                request.setAttribute(AUTH_ERROR_ATTR, e.getErrorCode());
            }
        }
        chain.doFilter(request, response);
    }
}
