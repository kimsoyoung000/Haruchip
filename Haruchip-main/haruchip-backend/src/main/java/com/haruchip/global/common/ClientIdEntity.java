package com.haruchip.global.common;

import jakarta.persistence.Column;
import jakarta.persistence.Id;
import jakarta.persistence.MappedSuperclass;
import jakarta.persistence.PostLoad;
import jakarta.persistence.PostPersist;
import jakarta.persistence.Transient;
import org.springframework.data.domain.Persistable;

import java.util.UUID;

/**
 * 클라이언트(Flutter)가 만든 문자열 ID 를 그대로 PK 로 쓰는 엔티티의 공통 부모.
 *
 * <p>Firestore 문서 ID / Dart 모델의 {@code String id} 를 그대로 보존해야
 * 기존 기기 로컬 데이터·Firestore 데이터를 손실 없이 이관할 수 있다.
 * ID 를 직접 할당하면 Spring Data 가 save() 때마다 merge(SELECT) 를 하므로
 * {@link Persistable} 로 "새 엔티티 여부"를 알려 INSERT 를 바로 하게 한다.
 */
@MappedSuperclass
public abstract class ClientIdEntity extends BaseTimeEntity implements Persistable<String> {

    @Id
    @Column(name = "id", length = 64, nullable = false, updatable = false)
    private String id;

    @Transient
    private boolean isNew = true;

    protected ClientIdEntity() {
    }

    protected ClientIdEntity(String id) {
        this.id = (id == null || id.isBlank()) ? UUID.randomUUID().toString() : id;
    }

    @Override
    public String getId() {
        return id;
    }

    @Override
    public boolean isNew() {
        return isNew;
    }

    @PostLoad
    @PostPersist
    void markNotNew() {
        this.isNew = false;
    }
}
