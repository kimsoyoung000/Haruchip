package com.haruchip.domain.file.service;

import com.haruchip.domain.file.repository.UploadedFileRepository;
import com.haruchip.global.config.StorageProperties;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;

import java.util.Optional;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * 업로드 파일 URL ↔ 파일명 변환 + 소유자 확인.
 * 프로필 사진에 외부 URL(추적 픽셀 등)을 넣지 못하게, "내가 하루칩에 올린 파일"만 허용한다 (보안 리뷰 M-3).
 */
@Component
@RequiredArgsConstructor
public class FileUrlResolver {

    private static final Pattern FILE_PATH = Pattern.compile(
            "/api/files/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.(?:jpg|png|webp|gif))$");

    private final UploadedFileRepository repository;
    private final StorageProperties props;

    /** 공개 URL 의 앞부분 (설정값 또는 현재 요청 서버 주소) */
    public String publicBase() {
        if (props.publicBaseUrl() != null && !props.publicBaseUrl().isBlank()) {
            return props.publicBaseUrl().replaceAll("/+$", "");
        }
        return ServletUriComponentsBuilder.fromCurrentContextPath().build().toUriString();
    }

    public String urlOf(String fileName) {
        return publicBase() + "/api/files/" + fileName;
    }

    /**
     * 사용자가 보낸 URL 이 "본인이 올린 하루칩 파일"이면 정규화된 URL 을 돌려준다.
     * 호스트 부분은 버리고 파일명만 신뢰한다 — 다른 도메인에 같은 경로를 붙인 URL 도 하루칩 주소로 바뀐다.
     */
    public Optional<String> canonicalOwnedUrl(Long ownerId, String url) {
        if (url == null) return Optional.empty();
        Matcher m = FILE_PATH.matcher(url.strip());
        if (!m.find()) return Optional.empty();
        String name = m.group(1);
        return repository.findById(name)
                .filter(f -> f.getOwnerId().equals(ownerId))
                .map(f -> urlOf(name));
    }
}
