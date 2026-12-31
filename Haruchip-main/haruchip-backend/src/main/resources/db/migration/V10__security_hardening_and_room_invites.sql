-- V10: 보안 보강 + 모임 초대 정식 API. 기존 V1~V9 는 수정하지 않고 추가만 한다.
-- 운영 DB 에는 앱 배포 "전에" 적용해야 한다 (ddl-auto: validate 라서 컬럼/테이블이 없으면 기동 실패).
-- 전부 IF NOT EXISTS 라서 재실행해도 안전하다.

-- [3] 카테고리 연동: 요청자(A)가 ACCEPTED 결과를 확인(ack)할 때까지 목록에 남긴다.
ALTER TABLE category_share_requests
  ADD COLUMN IF NOT EXISTS acked_at DATETIME(6) NULL;

-- [7] 강퇴된 사용자 차단 목록 (기존 코드/초대코드로 즉시 재입장 방지)
ALTER TABLE shared_sync_rooms
  ADD COLUMN IF NOT EXISTS banned_user_ids JSON NULL;
ALTER TABLE group_rooms
  ADD COLUMN IF NOT EXISTS banned_user_ids JSON NULL;

-- [17] Access Token 즉시 무효화: 로그아웃/탈퇴/전체 로그아웃 시 1 증가, JWT 의 tv 클레임과 비교
ALTER TABLE users
  ADD COLUMN IF NOT EXISTS token_version INT NOT NULL DEFAULT 0;

-- [5] 모임 초대 (방장/부방장 → 특정 친구). 수락하면 방 멤버가 된다.
CREATE TABLE IF NOT EXISTS room_invites (
    id VARCHAR(64) NOT NULL,
    room_id VARCHAR(64) NOT NULL,
    inviter_id BIGINT NOT NULL,
    target_id BIGINT NOT NULL,
    status VARCHAR(16) NOT NULL CHECK (status IN ('PENDING', 'ACCEPTED', 'REJECTED', 'CANCELED')),
    responded_at DATETIME(6) NULL,
    created_at DATETIME(6) NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    PRIMARY KEY (id),
    KEY idx_room_invites_target_status (target_id, status, created_at),
    KEY idx_room_invites_room_status (room_id, status),
    CONSTRAINT fk_room_invites_room FOREIGN KEY (room_id) REFERENCES group_rooms (id),
    CONSTRAINT fk_room_invites_inviter FOREIGN KEY (inviter_id) REFERENCES users (id),
    CONSTRAINT fk_room_invites_target FOREIGN KEY (target_id) REFERENCES users (id)
) ENGINE=InnoDB;

-- [15] 파일 접근 검사(requireRead)가 풀 스캔 LIKE 를 쓰지 않도록 참조 테이블을 둔다.
-- (원본은 JSON payload 안의 파일 URL 이라 LIKE 가 필요했음 → 업로드 소유자/방 코드 기준 인덱스로 대체)
-- 구현은 FileAccessService 참고. 스키마 변경 없음.
