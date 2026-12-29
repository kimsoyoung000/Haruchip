package com.haruchip.domain.appdata.service;

import com.haruchip.domain.projection.DomainChanged;
import org.springframework.context.ApplicationEventPublisher;
import com.haruchip.domain.appdata.entity.UserAppData;
import com.haruchip.domain.appdata.repository.UserAppDataRepository;
import com.haruchip.domain.user.entity.User;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Pattern;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class UserAppDataService {

    /** LocalStoreKeys 형식: 'haruchip.categories.v1' 처럼 영문/숫자/점/밑줄/하이픈 */
    private static final Pattern KEY_PATTERN = Pattern.compile("^[A-Za-z0-9._-]{1,100}$");

    private final UserAppDataRepository repository;
    private final UserService userService;
    private final ApplicationEventPublisher events;

    /** UserDataRemote.loadAll(uid) — key → json 문자열 */
    public Map<String, String> loadAll(Long userId) {
        Map<String, String> result = new LinkedHashMap<>();
        repository.findAllByUserId(userId).forEach(d -> result.put(d.getDataKey(), d.getJsonValue()));
        return result;
    }

    /** UserDataRemote.save(uid, key, value) — upsert */
    @Transactional
    public void save(Long userId, String key, String json) {
        validateKey(key);
        if (json.length() > UserAppData.MAX_VALUE_LENGTH) throw new BusinessException(ErrorCode.PAYLOAD_TOO_LARGE);
        repository.findByUserIdAndDataKey(userId, key).ifPresentOrElse(
                d -> d.updateValue(json),
                () -> {
                    User user = userService.getActiveUser(userId);
                    repository.save(new UserAppData(user, key, json));
                });
        events.publishEvent(new DomainChanged.AppData(userId, key, json));
    }

    /** UserDataRemote.remove(uid, key) */
    @Transactional
    public void remove(Long userId, String key) {
        validateKey(key);
        repository.deleteByUserIdAndDataKey(userId, key);
        events.publishEvent(new DomainChanged.AppData(userId, key, null));
    }

    private static void validateKey(String key) {
        if (key == null || !KEY_PATTERN.matcher(key).matches()) throw new BusinessException(ErrorCode.INVALID_INPUT);
    }
}
