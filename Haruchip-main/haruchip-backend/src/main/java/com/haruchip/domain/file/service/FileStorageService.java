package com.haruchip.domain.file.service;

import com.haruchip.domain.file.entity.UploadedFile;
import com.haruchip.domain.file.repository.UploadedFileRepository;
import com.haruchip.domain.user.service.UserService;
import com.haruchip.global.config.RateLimitProperties;
import com.haruchip.global.config.StorageProperties;
import com.haruchip.global.error.BusinessException;
import com.haruchip.global.error.ErrorCode;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.LocalDateTime;
import java.util.Arrays;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * 이미지 업로드/조회.
 * <ul>
 *   <li>확장자·Content-Type 헤더는 믿지 않고 파일 앞부분(매직 바이트)으로 이미지 종류를 판별 (§9-8)</li>
 *   <li>저장 경로에 사용자 입력(파일명·폴더)을 절대 쓰지 않는다 — 경로 조작(Path Traversal) 차단</li>
 *   <li>10MB 제한, 이미지(jpg/png/webp/gif)만. HEIC 는 메타데이터를 안전하게 지울 수 없어 받지 않는다</li>
 *   <li>저장 전에 위치정보(EXIF GPS) 등 메타데이터 제거 (보안 리뷰 M-5)</li>
 *   <li>사용자별 하루 업로드 개수 / 총 용량 제한 (보안 리뷰 M-4)</li>
 * </ul>
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class FileStorageService {

    public static final long MAX_BYTES = 10L * 1024 * 1024;
    private static final Pattern NAME = Pattern.compile("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.(jpg|png|webp|gif)$");
    private static final Pattern FOLDER = Pattern.compile("^[a-z0-9-]{1,40}$");

    private final UploadedFileRepository repository;
    private final UserService userService;
    private final com.haruchip.domain.user.repository.UserRepository userRepository;
    private final StorageProperties props;
    private final RateLimitProperties limits;
    private final Clock clock;

    public record Stored(String fileName, String contentType) {
    }

    @Transactional
    public Stored store(Long meId, MultipartFile file, String folder) {
        userService.getActiveUser(meId);
        // 같은 사용자의 동시 업로드가 쿼터 검사를 한꺼번에 통과하지 못하도록 사용자 행을 잠근다
        userRepository.findByIdForUpdate(meId).filter(u -> !u.isDeleted())
                .orElseThrow(() -> new BusinessException(ErrorCode.USER_NOT_FOUND));
        if (file == null || file.isEmpty()) throw new BusinessException(ErrorCode.FILE_INVALID);
        if (file.getSize() > MAX_BYTES) throw new BusinessException(ErrorCode.FILE_TOO_LARGE);
        String safeFolder = folder != null && FOLDER.matcher(folder).matches() ? folder : null;
        if (limits.enabled()) {
            long today = repository.countByOwnerIdAndCreatedAtAfter(meId, LocalDateTime.now(clock).minusDays(1));
            long total = repository.sumSizeBytesByOwnerId(meId);
            if (today >= limits.uploadsPerDay() || total + file.getSize() > limits.uploadBytesTotalMb() * 1024L * 1024L) {
                throw new BusinessException(ErrorCode.FILE_QUOTA_EXCEEDED);
            }
        }
        try {
            byte[] data;
            try (InputStream in = file.getInputStream()) {
                data = in.readNBytes((int) MAX_BYTES + 1);
            }
            if (data.length > MAX_BYTES) throw new BusinessException(ErrorCode.FILE_TOO_LARGE);
            ImageType type = ImageType.detect(Arrays.copyOf(data, Math.min(16, data.length)));
            if (type == null) throw new BusinessException(ErrorCode.FILE_INVALID);
            byte[] clean;
            try {
                // GIF 는 헤더(GIF8)만 위조한 임의 바이트를 막기 위해 블록 구조 전체를 검증한다
                clean = ImageMetadataStripper.strip(data, type.ext);
            } catch (IllegalArgumentException | IndexOutOfBoundsException e) {
                throw new BusinessException(ErrorCode.FILE_INVALID);
            }

            String name = UUID.randomUUID() + "." + type.ext;
            Path dir = root();
            Files.createDirectories(dir);
            Path target = dir.resolve(name).normalize();
            if (!target.startsWith(dir)) throw new BusinessException(ErrorCode.FILE_INVALID);
            Files.write(target, clean);
            // DB 저장/커밋이 실패(롤백)하면 디스크에 남은 파일도 지운다 (고아 파일 방지)
            if (org.springframework.transaction.support.TransactionSynchronizationManager.isSynchronizationActive()) {
                org.springframework.transaction.support.TransactionSynchronizationManager.registerSynchronization(
                        new org.springframework.transaction.support.TransactionSynchronization() {
                            @Override
                            public void afterCompletion(int status) {
                                if (status != STATUS_COMMITTED) deleteQuietly(name);
                            }
                        });
            }
            repository.save(new UploadedFile(name, meId, type.mime, clean.length, safeFolder));
            return new Stored(name, type.mime);
        } catch (IOException e) {
            throw new IllegalStateException("file store failed", e);
        }
    }

    /** 권한 확인 후 호출하는 파일 경로 해석. 인증·현재 관계는 FileAccessService에서 검사한다. */
    public Path resolve(String fileName) {
        if (fileName == null || !NAME.matcher(fileName).matches()) throw new BusinessException(ErrorCode.FILE_NOT_FOUND);
        Path dir = root();
        Path p = dir.resolve(fileName).normalize();
        if (!p.startsWith(dir) || !Files.isRegularFile(p)) throw new BusinessException(ErrorCode.FILE_NOT_FOUND);
        return p;
    }

    /**
     * 보관 기간 삭제(탈퇴 15일 후)용 — 디스크 파일을 지운다. 이름 형식·경로 검증은 {@link #resolve}와 같고,
     * 없거나 실패해도 예외를 던지지 않는다 (DB 삭제는 이미 끝났으므로).
     */
    public void deleteQuietly(String fileName) {
        if (fileName == null || !NAME.matcher(fileName).matches()) return;
        Path dir = root();
        Path p = dir.resolve(fileName).normalize();
        if (!p.startsWith(dir)) return;
        try {
            Files.deleteIfExists(p);
        } catch (java.io.IOException e) {
            log.warn("Retention: failed to delete file {}: {}", fileName, e.getMessage());
        }
    }

    public String contentTypeOf(String fileName) {
        String ext = fileName.substring(fileName.lastIndexOf('.') + 1);
        for (ImageType t : ImageType.values()) if (t.ext.equals(ext)) return t.mime;
        return "application/octet-stream";
    }

    private Path root() {
        return Path.of(props.dir()).toAbsolutePath().normalize();
    }

    enum ImageType {
        JPG("jpg", "image/jpeg"), PNG("png", "image/png"), WEBP("webp", "image/webp"),
        GIF("gif", "image/gif");

        final String ext;
        final String mime;

        ImageType(String ext, String mime) {
            this.ext = ext;
            this.mime = mime;
        }

        static ImageType detect(byte[] b) {
            if (b.length >= 3 && (b[0] & 0xFF) == 0xFF && (b[1] & 0xFF) == 0xD8 && (b[2] & 0xFF) == 0xFF) return JPG;
            if (b.length >= 8 && (b[0] & 0xFF) == 0x89 && b[1] == 'P' && b[2] == 'N' && b[3] == 'G') return PNG;
            if (b.length >= 6 && b[0] == 'G' && b[1] == 'I' && b[2] == 'F' && b[3] == '8'
                    && (b[4] == '7' || b[4] == '9') && b[5] == 'a') return GIF;
            if (b.length >= 12 && b[0] == 'R' && b[1] == 'I' && b[2] == 'F' && b[3] == 'F'
                    && b[8] == 'W' && b[9] == 'E' && b[10] == 'B' && b[11] == 'P') return WEBP;
            return null;
        }
    }
}
