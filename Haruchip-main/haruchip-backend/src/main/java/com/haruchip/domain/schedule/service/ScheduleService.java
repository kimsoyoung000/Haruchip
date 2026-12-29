package com.haruchip.domain.schedule.service;

import com.haruchip.domain.projection.DomainChanged;
import org.springframework.context.ApplicationEventPublisher;
import com.haruchip.domain.schedule.entity.ScheduleItem;
import com.haruchip.domain.schedule.repository.ScheduleItemRepository;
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
 * 일정/D-Day 항목별 동기화 — 앱 {@code PlanItem.toJson()} 문서를 그대로 주고받는다.
 * 날짜·카테고리 등 조회용 값만 컬럼으로 꺼내고, 문서 원본은 detail 에 보관해 손실 없이 돌려준다.
 */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class ScheduleService {

    private final ScheduleItemRepository repository;
    private final UserService userService;
    private final ApplicationEventPublisher events;

    /** from/to 를 주면 그 기간과 겹치는 일정만 (캘린더 월 보기), 없으면 전체 */
    public List<Map<String, Object>> list(Long userId, LocalDateTime from, LocalDateTime to) {
        List<ScheduleItem> items;
        if (from != null || to != null) {
            if (from == null || to == null || !from.isBefore(to)) {
                throw new BusinessException(ErrorCode.INVALID_INPUT, "from 은 to 보다 앞이어야 합니다.");
            }
            items = repository.findOverlapping(userId, from, to);
        } else {
            items = repository.findAllByUserIdAndDeletedFalseOrderByStartAtAscIdAsc(userId);
        }
        return items.stream().map(ScheduleService::toDoc).toList();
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

    @Transactional
    public void delete(Long userId, String id) {
        repository.findByIdAndUserId(ClientDocs.requireId(id), userId).ifPresent(repository::delete);
    }

    private ScheduleItem save(Long userId, String id, Map<String, Object> doc) {
        String title = ClientDocs.str(doc, "title", 200, false);
        LocalDateTime start = ClientDocs.dateTime(doc, "date", true);
        LocalDateTime end = ClientDocs.dateTime(doc, "endDate", false);
        boolean allDay = ClientDocs.bool(doc, "isAllDay", true);
        String categoryKey = ClientDocs.str(doc, "categoryKey", 32, false);
        String categoryId = ClientDocs.str(doc, "categoryInstanceId", 64, false);

        Map<String, Object> detail = new LinkedHashMap<>(doc);
        detail.put("id", id);
        String safeTitle = title == null ? "" : title;

        ScheduleItem item = repository.findById(id).orElse(null);
        if (item == null) {
            item = repository.save(ScheduleItem.builder()
                    .id(id).user(userService.getActiveUser(userId))
                    .title(safeTitle).startAt(start).endAt(end).allDay(allDay)
                    .categoryKey(categoryKey).categoryId(categoryId).planItemId(id).detail(detail)
                    .build());
        } else if (!item.getUser().getId().equals(userId)) {
            throw new BusinessException(ErrorCode.ITEM_ID_CONFLICT);
        }
        item.replaceFromPlan(categoryId, safeTitle, start, end, allDay, categoryKey, detail);
        List<String> rooms = doc.get("roomLinks") instanceof List<?> links
                ? links.stream().map(String::valueOf).toList() : List.of();
        events.publishEvent(new DomainChanged.Schedule(userId, id, rooms));
        return item;
    }

    static Map<String, Object> toDoc(ScheduleItem s) {
        Map<String, Object> doc = s.getDetail() == null ? new LinkedHashMap<>() : new LinkedHashMap<>(s.getDetail());
        doc.put("id", s.getId());
        return doc;
    }
}
