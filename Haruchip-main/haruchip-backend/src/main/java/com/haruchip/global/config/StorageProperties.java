package com.haruchip.global.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code haruchip.storage.*}
 * @param dir           업로드 파일 저장 폴더 (기본 ./uploads)
 * @param publicBaseUrl 이미지 URL 앞부분. 비우면 요청 들어온 서버 주소를 쓴다 (프록시/CDN 뒤면 지정)
 */
@ConfigurationProperties(prefix = "haruchip.storage")
public record StorageProperties(String dir, String publicBaseUrl) {
    public StorageProperties {
        if (dir == null || dir.isBlank()) dir = "./uploads";
    }
}
