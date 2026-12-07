package com.haruchip.domain.auth.dto;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** POST /api/auth/signup — 자체 회원가입 (이메일 + 비밀번호) */
public record SignupRequest(
        @NotBlank @Email @Size(max = 255) String email,
        @NotBlank
        @Size(min = 8, max = 64, message = "비밀번호는 8~64자로 입력해주세요.")
        @Pattern(regexp = "^(?=.*[A-Za-z])(?=.*\\d).+$", message = "비밀번호는 영문과 숫자를 모두 포함해야 합니다.")
        String password,
        @NotBlank
        @Pattern(regexp = "^\\S{2,10}$", message = "닉네임은 공백 없이 2~10자로 입력해주세요.")
        String nickname,
        @AssertTrue(message = "서비스 이용약관에 동의해주세요.") boolean serviceTermsAgreed,
        @AssertTrue(message = "개인정보 처리방침에 동의해주세요.") boolean privacyPolicyAgreed,
        boolean marketingAgreed
) {
    /**
     * BCrypt 는 72바이트까지만 처리한다. 한글은 1자 3바이트라 24자를 넘으면 걸린다 →
     * 사유 없는 400 대신 명확한 안내 (보안 리뷰 L-3)
     */
    @AssertTrue(message = "비밀번호가 너무 깁니다. 한글은 24자, 영문·숫자는 64자 이내로 입력해주세요.")
    public boolean isPasswordWithinByteLimit() {
        return password == null || password.getBytes(java.nio.charset.StandardCharsets.UTF_8).length <= 72;
    }

    /** 모바일 키보드 자동완성이 붙이는 앞뒤 공백 제거 (검증 전에 실행됨) */
    public SignupRequest {
        if (email != null) email = email.strip();
    }

    @Override
    public String toString() {
        // 비밀번호가 로그에 찍히지 않도록 (OWASP §9-9)
        return "SignupRequest[email=" + email + ", nickname=" + nickname + "]";
    }
}
