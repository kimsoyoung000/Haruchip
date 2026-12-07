package com.haruchip.domain.user.service;

import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** API 경계에서만 공개 UUID와 내부 PK를 변환한다. 숫자 PK 입력은 허용하지 않는다. */
@Component
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class PublicUserIds {
    public static final String PATTERN = "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$";
    private final UserRepository users;

    public Long internal(String publicId) {
        if (publicId == null || !publicId.matches(PATTERN)) throw new BusinessException(ErrorCode.INVALID_INPUT);
        return users.findByPublicId(publicId).filter(u -> !u.isDeleted())
                .orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND)).getId();
    }

    public String external(Long id) {
        return users.findById(id).orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND)).getPublicId();
    }
}
