-- =====================================================================
-- 하루칩 MariaDB 스키마 (MariaDB 10.11 / 11.x, utf8mb4_unicode_ci)
-- 생성: ./gradlew exportSchema  (Hibernate 엔티티 → MariaDB 방언 DDL 자동 추출)
-- 엔티티를 바꾸면 이 파일을 다시 생성해서 커밋한다. 운영(prod)은 ddl-auto=validate 라
-- 이 스키마와 엔티티가 다르면 서버가 기동되지 않는다.
-- =====================================================================

CREATE DATABASE IF NOT EXISTS haruchip
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;
USE haruchip;

-- 앱 전용 계정 예시 (비밀번호는 직접 지정)
-- CREATE USER 'haruchip'@'%' IDENTIFIED BY '********';
-- GRANT SELECT, INSERT, UPDATE, DELETE ON haruchip.* TO 'haruchip'@'%';



    create table categories (
        is_dashboard_hidden bit not null,
        is_deleted bit not null,
        created_at datetime(6) not null,
        deleted_at datetime(6),
        hidden_at datetime(6),
        updated_at datetime(6) not null,
        user_id bigint not null,
        category_key varchar(32) not null,
        name varchar(50) not null,
        icon varchar(64),
        id varchar(64) not null,
        background json,
        metadata json,
        typography json,
        primary key (id)
    ) engine=InnoDB;

    create table friend_relationships (
        created_at datetime(6) not null,
        id bigint not null auto_increment,
        owner_id bigint not null,
        target_id bigint not null,
        updated_at datetime(6) not null,
        status varchar(16) not null check (status in ('PENDING','INCOMING','ACCEPTED','BLOCKED')),
        alias varchar(20),
        primary key (id)
    ) engine=InnoDB;

    create table group_members (
        uses_custom_profile bit not null,
        created_at datetime(6) not null,
        id bigint not null auto_increment,
        updated_at datetime(6) not null,
        user_id bigint not null,
        color_hex varchar(9) not null,
        joined_with_code varchar(16),
        role varchar(16) not null check (role in ('HOST','SUB_HOST','MEMBER')),
        nickname varchar(20) not null,
        icon varchar(64) not null,
        room_id varchar(64) not null,
        profile_image_url varchar(1024),
        payout json,
        primary key (id)
    ) engine=InnoDB;

    create table group_rooms (
        is_deleted bit not null,
        created_at datetime(6) not null,
        deleted_at datetime(6),
        host_id bigint not null,
        settlement_confirmed_at datetime(6),
        updated_at datetime(6) not null,
        common_color_hex varchar(9) not null,
        confirmed_date varchar(10),
        invite_code varchar(16),
        category_tag varchar(20) not null,
        title varchar(50) not null,
        id varchar(64) not null,
        description varchar(500),
        notices json,
        payments json,
        settlement_history json,
        settlement_rounds json,
        votes json,
        primary key (id)
    ) engine=InnoDB;

    create table login_histories (
        new_user bit not null,
        success bit not null,
        created_at datetime(6) not null,
        failure_code varchar(8),
        id bigint not null auto_increment,
        user_id bigint,
        event_type varchar(16) not null check (event_type in ('SIGNUP','LOGIN','SOCIAL_LOGIN','REFRESH','LOGOUT','WITHDRAW')),
        provider varchar(16) check (provider in ('LOCAL','GOOGLE','KAKAO','NAVER','APPLE')),
        ip_address varchar(45),
        masked_identifier varchar(255),
        user_agent varchar(255),
        primary key (id)
    ) engine=InnoDB;

    create table refresh_tokens (
        created_at datetime(6) not null,
        expires_at datetime(6) not null,
        id bigint not null auto_increment,
        revoked_at datetime(6),
        user_id bigint not null,
        token_hash char(64) not null,
        primary key (id)
    ) engine=InnoDB;

    create table room_availabilities (
        created_at datetime(6) not null,
        id bigint not null auto_increment,
        updated_at datetime(6) not null,
        user_id bigint not null,
        room_id varchar(64) not null,
        dates json not null,
        primary key (id)
    ) engine=InnoDB;

    create table room_comments (
        author_id bigint not null,
        created_at datetime(6) not null,
        updated_at datetime(6) not null,
        author_name varchar(20) not null,
        author_icon varchar(64),
        id varchar(64) not null,
        room_id varchar(64) not null,
        content varchar(1000) not null,
        primary key (id)
    ) engine=InnoDB;

    create table room_invite_codes (
        created_at datetime(6) not null,
        created_by bigint not null,
        expires_at datetime(6) not null,
        code varchar(16) not null,
        room_id varchar(64) not null,
        primary key (code)
    ) engine=InnoDB;

    create table room_shared_events (
        is_all_day bit not null,
        is_deleted bit not null,
        is_shared_group_event bit not null,
        event_time varchar(5),
        author_id bigint not null,
        created_at datetime(6) not null,
        deleted_at datetime(6),
        end_date datetime(6),
        event_date datetime(6) not null,
        updated_at datetime(6) not null,
        id varchar(64) not null,
        room_id varchar(64) not null,
        location varchar(200),
        title varchar(200) not null,
        memo varchar(1000),
        participant_uids json,
        primary key (id)
    ) engine=InnoDB;

    create table schedule_items (
        fill_label_background bit not null,
        is_all_day bit not null,
        is_common_group_event bit not null,
        is_deleted bit not null,
        is_public bit not null,
        created_at datetime(6) not null,
        deleted_at datetime(6),
        end_at datetime(6) not null,
        start_at datetime(6) not null,
        updated_at datetime(6) not null,
        user_id bigint not null,
        label_color_hex varchar(9) not null,
        dday_type varchar(16) not null,
        source varchar(16) not null,
        category_key varchar(32) not null,
        category_id varchar(64),
        group_id varchar(64),
        id varchar(64) not null,
        plan_item_id varchar(64),
        title varchar(200) not null,
        detail json,
        primary key (id)
    ) engine=InnoDB;

    create table shared_sync_rooms (
        created_at datetime(6) not null,
        owner_id bigint,
        updated_at datetime(6) not null,
        updated_by bigint,
        version bigint,
        room_type varchar(32) not null check (room_type in ('CATEGORY_PARTNER','MILITARY')),
        room_code varchar(64) not null,
        member_user_ids json,
        payload json,
        primary key (room_code)
    ) engine=InnoDB;

    create table trash_items (
        created_at datetime(6) not null,
        deleted_at datetime(6) not null,
        updated_at datetime(6) not null,
        user_id bigint not null,
        entity_type varchar(16) not null check (entity_type in ('plan','goal','appointment','routine','diary','settlement','notice','vote','event','room','category','exam','birthday')),
        category_key varchar(32),
        author_name varchar(50),
        id varchar(64) not null,
        room_id varchar(64),
        original_title varchar(200) not null,
        original_data json,
        primary key (id)
    ) engine=InnoDB;

    create table uploaded_files (
        created_at datetime(6) not null,
        owner_id bigint not null,
        size_bytes bigint not null,
        updated_at datetime(6) not null,
        content_type varchar(32) not null,
        folder varchar(40),
        file_name varchar(64) not null,
        primary key (file_name)
    ) engine=InnoDB;

    create table user_app_data (
        created_at datetime(6) not null,
        id bigint not null auto_increment,
        updated_at datetime(6) not null,
        user_id bigint not null,
        data_key varchar(100) not null,
        json_value longtext not null,
        primary key (id)
    ) engine=InnoDB;

    create table users (
        is_deleted bit not null,
        privacy_policy_agreed bit not null,
        service_terms_agreed bit not null,
        tag char(4) not null,
        created_at datetime(6) not null,
        deleted_at datetime(6),
        id bigint not null auto_increment,
        last_login_at datetime(6),
        marketing_agreed_at datetime(6),
        required_terms_agreed_at datetime(6),
        updated_at datetime(6) not null,
        provider varchar(16) not null check (provider in ('LOCAL','GOOGLE','KAKAO','NAVER','APPLE')),
        role varchar(16) not null check (role in ('USER','ADMIN')),
        nickname varchar(20) not null,
        public_id varchar(36) not null,
        avatar_icon varchar(64) not null,
        password_hash varchar(100),
        legacy_firebase_uid varchar(128),
        profile_image_url varchar(1024),
        email varchar(255),
        provider_id varchar(255) not null,
        apple_refresh_ciphertext varchar(8192),
        primary key (id)
    ) engine=InnoDB;

    create index idx_categories_user 
       on categories (user_id, is_deleted);

    create index idx_categories_user_key 
       on categories (user_id, category_key);

    create index idx_friend_owner_status 
       on friend_relationships (owner_id, status);

    alter table if exists friend_relationships 
       add constraint uk_friend_owner_target unique (owner_id, target_id);

    create index idx_group_member_user 
       on group_members (user_id);

    alter table if exists group_members 
       add constraint uk_group_member unique (room_id, user_id);

    create index idx_group_rooms_host 
       on group_rooms (host_id);

    create index idx_login_hist_user_time 
       on login_histories (user_id, created_at);

    create index idx_login_hist_ip_time 
       on login_histories (ip_address, created_at);

    create index idx_refresh_token_user 
       on refresh_tokens (user_id);

    alter table if exists refresh_tokens 
       add constraint uk_refresh_token_hash unique (token_hash);

    alter table if exists room_availabilities 
       add constraint uk_room_availability unique (room_id, user_id);

    create index idx_room_comment_room 
       on room_comments (room_id, created_at);

    create index idx_invite_room 
       on room_invite_codes (room_id);

    create index idx_room_event_room_date 
       on room_shared_events (room_id, event_date);

    create index idx_schedule_user_start 
       on schedule_items (user_id, start_at);

    create index idx_schedule_category 
       on schedule_items (category_id);

    create index idx_schedule_group 
       on schedule_items (group_id);

    create index idx_trash_user_deleted 
       on trash_items (user_id, deleted_at);

    create index idx_uploaded_files_owner 
       on uploaded_files (owner_id);

    alter table if exists user_app_data 
       add constraint uk_app_data_user_key unique (user_id, data_key);

    create index idx_users_email 
       on users (email);

    create index idx_users_nickname 
       on users (nickname);

    alter table if exists users 
       add constraint uk_users_provider_pid unique (provider, provider_id);

    alter table if exists users 
       add constraint uk_users_nickname_tag unique (nickname, tag);

    alter table if exists users 
       add constraint uk_users_legacy_uid unique (legacy_firebase_uid);

    alter table if exists users 
       add constraint uk_users_public_id unique (public_id);

    alter table if exists categories 
       add constraint fk_categories_user 
       foreign key (user_id) 
       references users (id);

    alter table if exists friend_relationships 
       add constraint fk_friend_owner 
       foreign key (owner_id) 
       references users (id);

    alter table if exists friend_relationships 
       add constraint fk_friend_target 
       foreign key (target_id) 
       references users (id);

    alter table if exists group_members 
       add constraint fk_group_member_room 
       foreign key (room_id) 
       references group_rooms (id);

    alter table if exists group_members 
       add constraint fk_group_member_user 
       foreign key (user_id) 
       references users (id);

    alter table if exists group_rooms 
       add constraint fk_group_rooms_host 
       foreign key (host_id) 
       references users (id);

    alter table if exists refresh_tokens 
       add constraint fk_refresh_token_user 
       foreign key (user_id) 
       references users (id);

    alter table if exists room_availabilities 
       add constraint fk_availability_room 
       foreign key (room_id) 
       references group_rooms (id);

    alter table if exists room_availabilities 
       add constraint fk_availability_user 
       foreign key (user_id) 
       references users (id);

    alter table if exists room_comments 
       add constraint fk_room_comment_author 
       foreign key (author_id) 
       references users (id);

    alter table if exists room_comments 
       add constraint fk_room_comment_room 
       foreign key (room_id) 
       references group_rooms (id);

    alter table if exists room_invite_codes 
       add constraint fk_invite_creator 
       foreign key (created_by) 
       references users (id);

    alter table if exists room_invite_codes 
       add constraint fk_invite_room 
       foreign key (room_id) 
       references group_rooms (id);

    alter table if exists room_shared_events 
       add constraint fk_room_event_author 
       foreign key (author_id) 
       references users (id);

    alter table if exists room_shared_events 
       add constraint fk_room_event_room 
       foreign key (room_id) 
       references group_rooms (id);

    alter table if exists schedule_items 
       add constraint fk_schedule_user 
       foreign key (user_id) 
       references users (id);

    alter table if exists trash_items 
       add constraint fk_trash_user 
       foreign key (user_id) 
       references users (id);

    alter table if exists user_app_data 
       add constraint fk_app_data_user 
       foreign key (user_id) 
       references users (id);
