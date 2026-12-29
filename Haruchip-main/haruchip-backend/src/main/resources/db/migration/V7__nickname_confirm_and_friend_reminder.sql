-- 로그인 후 닉네임을 직접 정했는지, 친구 요청 '다시 알림'을 마지막으로 누른 시각
ALTER TABLE users ADD COLUMN nickname_confirmed BIT NOT NULL DEFAULT b'0';
ALTER TABLE friend_relationships ADD COLUMN reminded_at DATETIME(6) NULL;
