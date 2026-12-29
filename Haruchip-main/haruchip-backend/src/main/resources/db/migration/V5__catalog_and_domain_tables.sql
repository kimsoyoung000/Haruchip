-- 설계 문서 Part 2 에 정의가 온전히 있는 신규 테이블.
-- 문자셋·콜레이션은 외래키 호환을 위해 DB 기본값(utf8mb4_unicode_ci 로 생성)을 따른다.
CREATE TABLE category_palette_swatches (
  palette_key VARCHAR(48) NOT NULL,
  group_key VARCHAR(24) NOT NULL,
  row_index TINYINT UNSIGNED NOT NULL,
  col_index TINYINT UNSIGNED NOT NULL,
  color_hex VARCHAR(9) NOT NULL,
  label_ko VARCHAR(40) NOT NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (palette_key),
  UNIQUE KEY uk_palette_grid (row_index, col_index),
  KEY idx_palette_hex (color_hex)
) ENGINE=InnoDB;

CREATE TABLE category_default_themes (
  category_key VARCHAR(64) NOT NULL,
  palette_key VARCHAR(48) NOT NULL,
  override_color_hex VARCHAR(9) NULL,
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (category_key),
  CONSTRAINT fk_cat_default_theme_palette FOREIGN KEY (palette_key)
    REFERENCES category_palette_swatches (palette_key) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE fandom_catalog_groups (
  id VARCHAR(64) NOT NULL,
  name_ko VARCHAR(100) NOT NULL,
  name_en VARCHAR(100) NOT NULL DEFAULT '',
  group_type VARCHAR(16) NOT NULL DEFAULT 'other',
  fandom_name VARCHAR(80) NOT NULL DEFAULT '',
  debut_date DATE NULL,
  official_color_hex VARCHAR(9) NOT NULL DEFAULT '#FAF5FF',
  emoji VARCHAR(16) NOT NULL DEFAULT '✨',
  search_aliases JSON NULL,
  is_custom TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  KEY idx_fandom_group_type (group_type),
  KEY idx_fandom_group_name_ko (name_ko),
  KEY idx_fandom_group_name_en (name_en),
  CONSTRAINT ck_fandom_group_type CHECK (group_type IN ('boy','girl','coed','band','virtual','other'))
) ENGINE=InnoDB;

CREATE TABLE fandom_catalog_members (
  id VARCHAR(80) NOT NULL,
  group_id VARCHAR(64) NOT NULL,
  name_ko VARCHAR(80) NOT NULL,
  name_en VARCHAR(80) NOT NULL DEFAULT '',
  birth_date DATE NULL,
  position VARCHAR(60) NOT NULL DEFAULT '',
  emoji VARCHAR(16) NOT NULL DEFAULT '🎤',
  search_aliases JSON NULL,
  sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (id),
  KEY idx_fandom_cat_member_group (group_id, sort_order),
  CONSTRAINT fk_fandom_cat_member_group FOREIGN KEY (group_id)
    REFERENCES fandom_catalog_groups (id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE category_custom_tags (
  id BIGINT NOT NULL AUTO_INCREMENT,
  user_id BIGINT NOT NULL,
  category_id VARCHAR(64) NOT NULL,
  tag_label VARCHAR(40) NOT NULL,
  sort_order SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  UNIQUE KEY uk_cat_custom_tag (category_id, tag_label),
  KEY idx_cat_custom_tag_user (user_id),
  CONSTRAINT fk_cat_custom_tag_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_cat_custom_tag_cat FOREIGN KEY (category_id) REFERENCES categories (id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE schedule_item_room_links (
  schedule_item_id VARCHAR(64) NOT NULL,
  room_id VARCHAR(64) NOT NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (schedule_item_id, room_id),
  KEY idx_sched_room_link_room (room_id),
  CONSTRAINT fk_sched_room_link_item FOREIGN KEY (schedule_item_id) REFERENCES schedule_items (id) ON DELETE CASCADE,
  CONSTRAINT fk_sched_room_link_room FOREIGN KEY (room_id) REFERENCES group_rooms (id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE couple_relationships (
  category_id VARCHAR(64) NOT NULL,
  user_id BIGINT NOT NULL,
  start_date DATE NOT NULL,
  partner_name VARCHAR(40) NOT NULL DEFAULT '상대방',
  partner_icon VARCHAR(64) NOT NULL DEFAULT '💕',
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (category_id),
  KEY idx_couple_user (user_id),
  CONSTRAINT fk_couple_cat FOREIGN KEY (category_id) REFERENCES categories (id) ON DELETE CASCADE,
  CONSTRAINT fk_couple_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE couple_reunion_periods (
  id BIGINT NOT NULL AUTO_INCREMENT,
  category_id VARCHAR(64) NOT NULL,
  breakup_date DATE NOT NULL,
  reunite_date DATE NULL,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  KEY idx_reunion_cat (category_id, breakup_date),
  CONSTRAINT fk_reunion_couple FOREIGN KEY (category_id) REFERENCES couple_relationships (category_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE y2k_diary_days (
  id BIGINT NOT NULL AUTO_INCREMENT,
  user_id BIGINT NOT NULL,
  category_id VARCHAR(64) NOT NULL,
  date_key CHAR(10) NOT NULL,
  diary_text TEXT NULL,
  stickers_json JSON NULL,
  sound_enabled TINYINT(1) NOT NULL DEFAULT 1,
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  UNIQUE KEY uk_y2k_cat_date (category_id, date_key),
  KEY idx_y2k_user (user_id),
  CONSTRAINT fk_y2k_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_y2k_cat FOREIGN KEY (category_id) REFERENCES categories (id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE y2k_diary_todos (
  id VARCHAR(64) NOT NULL,
  diary_day_id BIGINT NOT NULL,
  title VARCHAR(200) NOT NULL,
  is_completed TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  KEY idx_y2k_todo_day (diary_day_id),
  CONSTRAINT fk_y2k_todo_day FOREIGN KEY (diary_day_id) REFERENCES y2k_diary_days (id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 문서에서 마지막 외래키가 잘려 있어 ON DELETE SET NULL 로 보완했다.
CREATE TABLE fandom_user_profiles (
  category_id VARCHAR(64) NOT NULL,
  user_id BIGINT NOT NULL,
  catalog_group_id VARCHAR(64) NULL,
  group_name VARCHAR(100) NOT NULL,
  fandom_name VARCHAR(80) NOT NULL DEFAULT '',
  debut_date DATE NULL,
  stan_start_date DATE NULL,
  topkku_config JSON NULL,
  album_photos JSON NULL,
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (category_id),
  KEY idx_fandom_user_prof_user (user_id),
  CONSTRAINT fk_fandom_user_prof_cat FOREIGN KEY (category_id) REFERENCES categories (id) ON DELETE CASCADE,
  CONSTRAINT fk_fandom_user_prof_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_fandom_user_prof_catalog FOREIGN KEY (catalog_group_id)
    REFERENCES fandom_catalog_groups (id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE user_widget_configs (
  id VARCHAR(64) NOT NULL,
  user_id BIGINT NOT NULL,
  device_id VARCHAR(64) NULL,
  widget_type VARCHAR(32) NOT NULL DEFAULT 'single_dday',
  widget_size_key VARCHAR(16) NOT NULL DEFAULT '2x2',
  display_mode VARCHAR(24) NOT NULL DEFAULT 'allDday',
  selected_category_id VARCHAR(64) NULL,
  pinned_item_id VARCHAR(64) NULL,
  theme_preset VARCHAR(32) NOT NULL DEFAULT 'white',
  opacity DECIMAL(3,2) NOT NULL DEFAULT 1.00,
  text_color_mode VARCHAR(16) NOT NULL DEFAULT 'auto',
  custom_text_color_hex VARCHAR(9) NOT NULL DEFAULT '#1F2937',
  accent_color_hex VARCHAR(9) NOT NULL DEFAULT '#F59E0B',
  custom_background_color_hex VARCHAR(9) NULL,
  background_image_url VARCHAR(1024) NULL,
  photo_overlay_mode VARCHAR(16) NOT NULL DEFAULT 'dark',
  show_date TINYINT(1) NOT NULL DEFAULT 1,
  my_events_only TINYINT(1) NOT NULL DEFAULT 0,
  custom_title VARCHAR(80) NULL,
  font_style_key VARCHAR(32) NOT NULL DEFAULT 'pretendard',
  card_radius DECIMAL(5,2) NOT NULL DEFAULT 22.00,
  is_premium_theme TINYINT(1) NOT NULL DEFAULT 0,
  theme_asset_key VARCHAR(64) NULL,
  updated_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6) ON UPDATE CURRENT_TIMESTAMP(6),
  PRIMARY KEY (id),
  KEY idx_widget_user_device (user_id, device_id),
  KEY idx_widget_cat (selected_category_id),
  CONSTRAINT fk_widget_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_widget_cat FOREIGN KEY (selected_category_id) REFERENCES categories (id) ON DELETE SET NULL,
  CONSTRAINT fk_widget_plan FOREIGN KEY (pinned_item_id) REFERENCES schedule_items (id) ON DELETE SET NULL,
  CONSTRAINT ck_widget_opacity CHECK (opacity >= 0.00 AND opacity <= 1.00)
) ENGINE=InnoDB;
