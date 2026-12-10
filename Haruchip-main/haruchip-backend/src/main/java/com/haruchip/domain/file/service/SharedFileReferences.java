package com.haruchip.domain.file.service;

import com.haruchip.domain.file.repository.UploadedFileRepository;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

import java.net.URI;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

/** 공유 payload에 새로 소개하는 파일은 업로더 본인만 공유할 수 있다. */
@Component
@RequiredArgsConstructor
public class SharedFileReferences {
    private final UploadedFileRepository files;
    private static final java.util.regex.Pattern PATH = java.util.regex.Pattern.compile(
            "^/api/files/([0-9a-f-]{36}\\.(?:jpg|png|webp|gif))$");

    public Set<String> names(Object value) {
        Set<String> names = new HashSet<>();
        collect(value, names);
        return names;
    }

    private void collect(Object value, Set<String> names) {
        if (value instanceof Map<?, ?> map) map.values().forEach(v -> collect(v, names));
        else if (value instanceof Iterable<?> list) list.forEach(v -> collect(v, names));
        else if (value instanceof String text) {
            try {
                String path = URI.create(text).getPath();
                if (path == null) return;
                var m = PATH.matcher(path);
                if (m.matches()) names.add(m.group(1));
            } catch (IllegalArgumentException ignored) { }
        }
    }

    public void validateNewReferences(Long uploader, Object oldPayload, Object patch) {
        Set<String> introduced = names(patch);
        introduced.removeAll(names(oldPayload));
        for (String name : introduced) {
            if (files.findById(name).filter(f -> f.getOwnerId().equals(uploader)).isEmpty()) {
                throw new BusinessException(ErrorCode.FILE_NOT_FOUND);
            }
        }
    }
}
