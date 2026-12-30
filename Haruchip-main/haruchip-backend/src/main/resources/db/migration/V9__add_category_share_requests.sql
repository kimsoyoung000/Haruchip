-- 카테고리 연동 요청 (커플 · 여행 · 군대 · 결혼준비). 소영 초안(docs/) 그대로 적용.
-- 기존 V1~V8 및 기존 테이블/컬럼은 수정하지 않는다. 새 테이블만 추가.
-- shared_room_code 에는 서버 내부 형식({prefix}_{내부ID}_{내부ID}, 64자 이하)을 저장하고 응답 때 공개 ID로 바꾼다.

CREATE TABLE category_share_requests (
    id VARCHAR(64) NOT NULL,
    requester_id BIGINT NOT NULL,
    recipient_id BIGINT NOT NULL,
    category_key VARCHAR(32) NOT NULL CHECK (category_key IN ('couple', 'travel', 'military', 'wedding')),
    share_scope VARCHAR(16) NOT NULL CHECK (share_scope IN ('CATEGORY', 'TRIP')),
    source_category_id VARCHAR(64) NULL,
    source_category_name VARCHAR(50) NULL,
    target_trip_id VARCHAR(64) NULL,
    target_trip_title VARCHAR(200) NULL,
    shared_room_code VARCHAR(64) NOT NULL,
    status VARCHAR(16) NOT NULL CHECK (status IN ('PENDING', 'ACCEPTED', 'REJECTED', 'CANCELED')),
    snapshot_payload JSON NULL,
    version BIGINT NOT NULL DEFAULT 0,
    responded_at DATETIME(6) NULL,
    created_at DATETIME(6) NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    PRIMARY KEY (id),
    KEY idx_csr_recipient_status (recipient_id, status, created_at),
    KEY idx_csr_requester_status (requester_id, status, created_at),
    KEY idx_csr_room_code (shared_room_code),
    KEY idx_csr_target_trip (target_trip_id),
    CONSTRAINT fk_csr_requester FOREIGN KEY (requester_id) REFERENCES users (id),
    CONSTRAINT fk_csr_recipient FOREIGN KEY (recipient_id) REFERENCES users (id)
) ENGINE=InnoDB;
