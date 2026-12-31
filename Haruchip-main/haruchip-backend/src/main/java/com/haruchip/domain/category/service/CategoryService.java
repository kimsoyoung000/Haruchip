package com.haruchip.domain.category.service;

import com.haruchip.domain.projection.DomainChanged;
import org.springframework.context.ApplicationEventPublisher;
import com.haruchip.domain.category.entity.Category;
import com.haruchip.domain.category.repository.CategoryRepository;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.common.ClientDocs;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 카테고리 항목별 동기화 — 앱 {@code CategoryModel.toJson()} 문서를 그대로 주고받는다.
 * 항상 토큰의 사용자 것만 다룬다 (URL 에 uid 없음, §9-1).
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class CategoryService {

    private final CategoryRepository repository;
    private final UserService userService;
    private final ApplicationEventPublisher events;

    public List<Map<String, Object>> list(Long userId) {
        return repository.findAllByUserIdOrderByCreatedAtAscIdAsc(userId).stream().map(CategoryService::toDoc).toList();
    }

    @Transactional
    public Map<String, Object> upsert(Long userId, String pathId, Map<String, Object> doc) {
        return toDoc(save(userId, ClientDocs.matchId(pathId, doc), doc));
    }

    @Transactional
    public void upsertAll(Long userId, List<Map<String, Object>> docs) {
        if (docs.size() > ClientDocs.MAX_BULK_ITEMS) throw new BusinessException(ErrorCode.TOO_MANY_ITEMS);
        for (Map<String, Object> doc : docs) save(userId, ClientDocs.idOf(doc), doc);
    }

    /** 앱 목록에서 완전히 빠진 항목 제거. 이미 없으면 그대로 성공 (재시도 안전) */
    @Transactional
    public void delete(Long userId, String id) {
        repository.findByIdAndUserId(ClientDocs.requireId(id), userId).ifPresent(repository::delete);
    }

    private Category save(Long userId, String id, Map<String, Object> doc) {
        String key = ClientDocs.str(doc, "categoryKey", 64, true);
        String name = ClientDocs.str(doc, "name", 50, true);
        String icon = ClientDocs.str(doc, "icon", 64, false);
        var typography = ClientDocs.map(doc, "typography");
        var background = ClientDocs.map(doc, "background");
        var metadata = ClientDocs.map(doc, "metadata");
        int sortOrder = ClientDocs.integer(doc, "sortOrder", 0, 0, 100_000);
        boolean hidden = ClientDocs.bool(doc, "isDashboardHidden", false);
        var hiddenAt = ClientDocs.dateTime(doc, "hiddenAt", false);
        boolean deleted = ClientDocs.bool(doc, "isDeleted", false);
        var deletedAt = ClientDocs.dateTime(doc, "deletedAt", false);

        Category category = repository.findById(id).orElse(null);
        if (category == null) {
            category = repository.save(Category.builder()
                    .id(id).user(userService.getActiveUser(userId))
                    .categoryKey(key).name(name).build());
        } else if (!category.getUser().getId().equals(userId)) {
            // 다른 사용자의 항목 ID — 덮어쓰지 않는다 (타인 데이터 변조 방지)
            throw new BusinessException(ErrorCode.ITEM_ID_CONFLICT);
        }
        category.replace(key, name, icon, typography, background, metadata, hidden, hiddenAt, deleted, deletedAt, sortOrder);
        events.publishEvent(new DomainChanged.Category(userId, id));
        return category;
    }

    static Map<String, Object> toDoc(Category c) {
        Map<String, Object> doc = new LinkedHashMap<>();
        doc.put("id", c.getId());
        doc.put("categoryKey", c.getCategoryKey());
        doc.put("name", c.getName());
        doc.put("icon", c.getIcon());
        // 서버 생성 시각(UTC). 앱은 카테고리 createdAt 을 화면 계산에 쓰지 않는다
        doc.put("createdAt", c.getCreatedAt() == null ? null : ClientDocs.iso(c.getCreatedAt()) + "Z");
        doc.put("typography", c.getTypography());
        doc.put("background", c.getBackground());
        if (c.getMetadata() != null) doc.put("metadata", c.getMetadata());
        doc.put("sortOrder", c.getSortOrder());
        doc.put("isDashboardHidden", c.isDashboardHidden());
        if (c.getHiddenAt() != null) doc.put("hiddenAt", ClientDocs.iso(c.getHiddenAt()));
        doc.put("isDeleted", c.isDeleted());
        if (c.getDeletedAt() != null) doc.put("deletedAt", ClientDocs.iso(c.getDeletedAt()));
        return doc;
    }
}
