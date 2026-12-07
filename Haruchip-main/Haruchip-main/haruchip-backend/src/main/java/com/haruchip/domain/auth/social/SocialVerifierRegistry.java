package com.haruchip.domain.auth.social;

import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import org.springframework.stereotype.Component;

import java.util.EnumMap;
import java.util.List;
import java.util.Map;

/** provider → 검증기 매핑. 새 소셜(네이버 등)은 SocialTokenVerifier 구현체만 추가하면 자동 등록된다. */
@Component
public class SocialVerifierRegistry {

    private final Map<AuthProvider, SocialTokenVerifier> verifiers = new EnumMap<>(AuthProvider.class);

    public SocialVerifierRegistry(List<SocialTokenVerifier> list) {
        list.forEach(v -> verifiers.put(v.provider(), v));
    }

    public SocialTokenVerifier get(AuthProvider provider) {
        SocialTokenVerifier v = verifiers.get(provider);
        if (v == null) throw new BusinessException(ErrorCode.UNSUPPORTED_PROVIDER);
        return v;
    }
}
