package com.haruchip.domain.file.repository;

import com.haruchip.domain.file.entity.UploadedFile;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.LocalDateTime;

public interface UploadedFileRepository extends JpaRepository<UploadedFile, String> {

    long countByOwnerIdAndCreatedAtAfter(Long ownerId, LocalDateTime after);

    @Query("select coalesce(sum(f.sizeBytes), 0) from UploadedFile f where f.ownerId = :ownerId")
    long sumSizeBytesByOwnerId(@Param("ownerId") Long ownerId);
}
