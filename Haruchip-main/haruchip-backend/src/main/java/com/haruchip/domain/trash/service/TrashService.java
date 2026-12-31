package com.haruchip.domain.trash.service;

import com.haruchip.domain.trash.entity.TrashEntityType;
import com.haruchip.domain.trash.entity.TrashItem;
import com.haruchip.domain.trash.repository.TrashItemRepository;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.common.ClientDocs;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 휴지통 항목별 동기화 — 앱 {@code TrashItem.toJson()} 문서를 그대로 주고받는다.
 * 30일 지난 항목의 서버 자동 파기는 아직 없다 (사람 확인 후 배치로 추가, CLAUDE.md ⑤).
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class TrashService {

    private final TrashItemRepository repository;
    private final UserService userService;

    public List<Map<String, Object>> list(Long userId) {
        return repository.findAllByUserIdOrderByDeletedAtDesc(userId).stream().map(TrashService::toDoc).toList();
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

    /** 복구했거나 영구삭제한 항목을 휴지통 목록에서 제거 */
    @Transactional
    public void delete(Long userId, String id) {
        repository.findByIdAndUserId(ClientDocs.requireId(id), userId).ifPresent(repository::delete);
    }

    private TrashItem save(Long userId, String id, Map<String, Object> doc) {
        TrashEntityType type = parseType(ClientDocs.str(doc, "entityType", 16, true));
        String title = ClientDocs.str(doc, "originalTitle", 200, true);
        LocalDateTime deletedAt = ClientDocs.dateTime(doc, "deletedAt", true);
        var originalData = ClientDocs.map(doc, "originalData");
        String categoryKey = ClientDocs.str(doc, "categoryKey", 64, false);
        String roomId = ClientDocs.str(doc, "roomId", 64, false);
        String authorName = ClientDocs.str(doc, "authorName", 50, false);

        TrashItem item = repository.findById(id).orElse(null);
        if (item == null) {
            item = repository.save(TrashItem.builder()
                    .id(id).user(userService.getActiveUser(userId))
                    .entityType(type).originalTitle(title).deletedAt(deletedAt).build());
        } else if (!item.getUser().getId().equals(userId)) {
            throw new BusinessException(ErrorCode.ITEM_ID_CONFLICT);
        }
        item.replace(type, title, deletedAt, originalData, categoryKey, roomId, authorName);
        // 소유자는 요청 본문 값을 믿지 않고 토큰의 사용자로 고정한다 (타인 사칭 방지)
        item.replaceExtras(ClientDocs.str(doc, "categoryId", 64, false), userId,
                ClientDocs.str(doc, "trashScope", 32, false), ClientDocs.bool(doc, "detachedFromShared", false));
        return item;
    }

    private static TrashEntityType parseType(String value) {
        try {
            return TrashEntityType.valueOf(value);
        } catch (IllegalArgumentException e) {
            throw new BusinessException(ErrorCode.INVALID_INPUT, "입력값이 올바르지 않습니다: entityType");
        }
    }

    static Map<String, Object> toDoc(TrashItem t) {
        Map<String, Object> doc = new LinkedHashMap<>();
        doc.put("id", t.getId());
        doc.put("entityType", t.getEntityType().name());
        doc.put("originalTitle", t.getOriginalTitle());
        doc.put("deletedAt", ClientDocs.iso(t.getDeletedAt()));
        doc.put("originalData", t.getOriginalData());
        doc.put("categoryKey", t.getCategoryKey());
        doc.put("roomId", t.getRoomId());
        doc.put("authorName", t.getAuthorName());
        doc.put("categoryId", t.getCategoryId());
        doc.put("ownerUserId", t.getOwnerUserId() == null ? null : t.getUser().getPublicId());
        doc.put("trashScope", t.getTrashScope());
        doc.put("detachedFromShared", t.isDetachedFromShared());
        return doc;
    }
}
