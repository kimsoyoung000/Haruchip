package com.haruchip.domain.user.service;

import com.haruchip.domain.auth.service.RefreshTokenService;
import com.haruchip.domain.auth.social.AppleOAuthClient;
import com.haruchip.domain.retention.WithdrawnUserPurger;
import com.haruchip.domain.user.entity.AuthProvider;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.repository.UserRepository;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import com.haruchip.global.security.ActiveUserChecker;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.time.Clock;
import java.time.LocalDateTime;

/** 본인 계정 삭제: 공유 관계 정리, 모든 세션 폐기, 개인 데이터 영구 파기. */
@Service
@RequiredArgsConstructor
public class AccountDeletionService {
    private final UserService users;
    private final UserRepository repository;
    private final AccountCleanupService cleanup;
    private final WithdrawnUserPurger purger;
    private final RefreshTokenService tokens;
    private final ActiveUserChecker activeUsers;
    private final AppleOAuthClient apple;
    private final Clock clock;

    @Transactional
    public void delete(Long userId) {
        User user = users.getActiveUser(userId);
        if (user.getProvider() == AuthProvider.APPLE) apple.revoke(user.getAppleRefreshCiphertext());
        LocalDateTime now = LocalDateTime.now(clock);
        cleanup.detachFromSharedSpaces(userId, now);
        user.withdraw(now);
        tokens.revokeAll(userId);
        repository.flush();
        if (purger.purgeInCurrentTransaction(userId) != WithdrawnUserPurger.Result.PURGED) {
            throw new BusinessException(ErrorCode.INTERNAL_ERROR);
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override public void afterCommit() { activeUsers.evict(userId); }
        });
    }
}
