package com.haruchip.domain.file.entity;

import com.haruchip.global.common.BaseTimeEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.NoArgsConstructor;

/**
 * 업로드한 이미지 — Firebase Storage users/{uid}/uploads/... 대체.
 * 실제 파일은 서버 디스크(haruchip.storage.dir)에 무작위 이름으로 저장하고, 누가 올렸는지는 여기 기록한다.
 */
@Getter
@Entity
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Table(name = "uploaded_files", indexes = @Index(name = "idx_uploaded_files_owner", columnList = "owner_id"))
public class UploadedFile extends BaseTimeEntity {

    /** 저장 파일명 (UUID.확장자) — URL 에 그대로 쓰인다 */
    @Id
    @Column(name = "file_name", length = 64)
    private String fileName;

    @Column(name = "owner_id", nullable = false)
    private Long ownerId;

    @Column(name = "content_type", nullable = false, length = 32)
    private String contentType;

    @Column(name = "size_bytes", nullable = false)
    private long sizeBytes;

    /** 업로드 목적 (baby, pet, category-background, profile …) — 경로에는 쓰지 않는다 */
    @Column(length = 40)
    private String folder;

    public UploadedFile(String fileName, Long ownerId, String contentType, long sizeBytes, String folder) {
        this.fileName = fileName;
        this.ownerId = ownerId;
        this.contentType = contentType;
        this.sizeBytes = sizeBytes;
        this.folder = folder;
    }
}
