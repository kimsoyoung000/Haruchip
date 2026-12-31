package com.haruchip.global.ratelimit;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.haruchip.global.error.ErrorCode;
import com.haruchip.global.error.ErrorResponse;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ReadListener;
import jakarta.servlet.ServletException;
import jakarta.servlet.ServletInputStream;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.http.MediaType;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.nio.charset.StandardCharsets;

/**
 * JSON 요청 본문 크기 상한 (보안 리뷰 M-4). 서비스의 크기 검사는 JSON 을 전부 메모리에 읽은 뒤라
 * 수백 MB 본문으로 힙을 고갈시킬 수 있었다 → 읽기 전에 Content-Length 로, 길이를 모르면 읽는 도중에 끊는다.
 * 멀티파트(사진 업로드)는 spring.servlet.multipart 설정(10MB)이 따로 막는다.
 */
@RequiredArgsConstructor
public class RequestSizeLimitFilter extends OncePerRequestFilter {

    private final long maxBytes;
    private final ObjectMapper objectMapper;

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        // multipart 예외는 사진 업로드(POST /api/files) 하나뿐이다 — 크기는 spring.servlet.multipart(10MB)가 막는다.
        // 다른 경로에서 Content-Type 만 multipart 로 바꿔 JSON 상한을 피하는 우회를 막는다.
        String ct = req.getContentType();
        if (ct != null && ct.toLowerCase().startsWith("multipart/")
                && "POST".equals(req.getMethod()) && "/api/files".equals(req.getRequestURI())) {
            chain.doFilter(req, res);
            return;
        }
        long len = req.getContentLengthLong();
        if (len > maxBytes) {
            reject(res);
            return;
        }
        chain.doFilter(len >= 0 ? req : new LimitedRequest(req, maxBytes), res);
    }

    private void reject(HttpServletResponse res) throws IOException {
        res.setStatus(413);
        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
        res.setCharacterEncoding(StandardCharsets.UTF_8.name());
        objectMapper.writeValue(res.getWriter(), ErrorResponse.of(ErrorCode.PAYLOAD_TOO_LARGE));
    }

    /** 길이를 모르는(chunked) 본문은 읽으면서 세다가 상한을 넘으면 예외 → 400/413 */
    static final class LimitedRequest extends HttpServletRequestWrapper {
        private final long max;

        LimitedRequest(HttpServletRequest req, long max) {
            super(req);
            this.max = max;
        }

        /** getReader() 로 읽어도 같은 상한이 적용되도록 제한된 getInputStream() 위에 만든다 */
        @Override
        public java.io.BufferedReader getReader() throws IOException {
            String enc = getCharacterEncoding();
            java.nio.charset.Charset cs = enc == null ? StandardCharsets.UTF_8 : java.nio.charset.Charset.forName(enc);
            return new java.io.BufferedReader(new java.io.InputStreamReader(getInputStream(), cs));
        }

        @Override
        public ServletInputStream getInputStream() throws IOException {
            ServletInputStream in = super.getInputStream();
            return new ServletInputStream() {
                private long count;

                @Override
                public int read() throws IOException {
                    int b = in.read();
                    if (b >= 0 && ++count > max) throw new PayloadTooLargeException();
                    return b;
                }

                @Override
                public int read(byte[] buf, int off, int len) throws IOException {
                    int n = in.read(buf, off, len);
                    if (n > 0 && (count += n) > max) throw new PayloadTooLargeException();
                    return n;
                }

                @Override
                public boolean isFinished() {
                    return in.isFinished();
                }

                @Override
                public boolean isReady() {
                    return in.isReady();
                }

                @Override
                public void setReadListener(ReadListener l) {
                    in.setReadListener(l);
                }
            };
        }
    }

    public static final class PayloadTooLargeException extends IOException {
        public PayloadTooLargeException() {
            super("request body too large");
        }
    }
}
