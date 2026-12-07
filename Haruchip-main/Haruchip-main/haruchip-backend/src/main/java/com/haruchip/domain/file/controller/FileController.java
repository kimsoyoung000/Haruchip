package com.haruchip.domain.file.controller;

import com.haruchip.domain.file.service.FileStorageService;
import com.haruchip.global.config.StorageProperties;
import com.haruchip.global.security.AuthUser;
import lombok.RequiredArgsConstructor;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;

import java.nio.file.Path;
import java.time.Duration;
import java.util.Map;

/**
 * <pre>
 * POST /api/files  (multipart: file, folder)  → 201 {"url": "http://…/api/files/{uuid}.jpg"}   (로그인 필요)
 * GET  /api/files/{fileName}                 → 이미지 (로그인 및 현재 권한 확인)
 * </pre>
 */
@RestController
@RequestMapping("/api/files")
@RequiredArgsConstructor
public class FileController {

    private final FileStorageService storage;
    private final StorageProperties props;
    private final com.haruchip.domain.file.service.FileAccessService access;

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ResponseEntity<Map<String, String>> upload(@AuthenticationPrincipal AuthUser me,
                                                      @RequestPart("file") MultipartFile file,
                                                      @RequestParam(value = "folder", required = false) String folder) {
        FileStorageService.Stored stored = storage.store(me.id(), file, folder);
        String base = props.publicBaseUrl() != null && !props.publicBaseUrl().isBlank()
                ? props.publicBaseUrl().replaceAll("/+$", "")
                : ServletUriComponentsBuilder.fromCurrentContextPath().build().toUriString();
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(Map.of("url", base + "/api/files/" + stored.fileName(), "fileName", stored.fileName()));
    }

    @GetMapping("/{fileName}")
    public ResponseEntity<Resource> get(@AuthenticationPrincipal AuthUser me, @PathVariable String fileName) {
        access.requireRead(me.id(), fileName);
        Path path = storage.resolve(fileName);
        return ResponseEntity.ok()
                .contentType(MediaType.parseMediaType(storage.contentTypeOf(fileName)))
                .cacheControl(CacheControl.noStore())
                .header("X-Content-Type-Options", "nosniff")
                .header(HttpHeaders.CONTENT_DISPOSITION, "inline")
                .body(new FileSystemResource(path));
    }
}
