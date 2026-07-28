-- 01：创建 staging 原始层。原始层刻意不设业务主键和外键，以接收重复、缺失和异常记录。
USE bilibili_analysis;

DROP TABLE IF EXISTS stg_video_daily;
DROP TABLE IF EXISTS stg_creator_daily;
DROP TABLE IF EXISTS stg_video;
DROP TABLE IF EXISTS stg_creator;
DROP TABLE IF EXISTS stg_category;

CREATE TABLE stg_category (
    source_row_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    category_id BIGINT NULL,
    category_name VARCHAR(100) NULL,
    parent_category VARCHAR(100) NULL,
    view_multiplier DECIMAL(10,4) NULL,
    interaction_multiplier DECIMAL(10,4) NULL,
    ingested_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE stg_creator (
    source_row_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    creator_id VARCHAR(32) NULL,
    creator_name VARCHAR(255) NULL,
    created_at DATE NULL,
    primary_category_id BIGINT NULL,
    initial_followers BIGINT NULL,
    creator_level INT NULL,
    is_verified TINYINT NULL,
    ingested_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE stg_video (
    source_row_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    video_id VARCHAR(32) NULL,
    creator_id VARCHAR(32) NULL,
    category_id BIGINT NULL,
    title VARCHAR(500) NULL,
    publish_time DATETIME NULL,
    duration_seconds INT NULL,
    content_quality_score DECIMAL(10,4) NULL,
    is_breakout TINYINT NULL,
    ingested_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE stg_video_daily (
    source_row_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    video_id VARCHAR(32) NULL,
    stat_date DATE NULL,
    days_since_publish INT NULL,
    daily_views BIGINT NULL,
    daily_likes BIGINT NULL,
    daily_coins BIGINT NULL,
    daily_favorites BIGINT NULL,
    daily_comments BIGINT NULL,
    daily_danmaku BIGINT NULL,
    daily_shares BIGINT NULL,
    cumulative_views BIGINT NULL,
    cumulative_likes BIGINT NULL,
    cumulative_coins BIGINT NULL,
    cumulative_favorites BIGINT NULL,
    cumulative_comments BIGINT NULL,
    cumulative_danmaku BIGINT NULL,
    cumulative_shares BIGINT NULL,
    ingested_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE stg_creator_daily (
    source_row_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    creator_id VARCHAR(32) NULL,
    stat_date DATE NULL,
    follower_count BIGINT NULL,
    daily_follower_growth BIGINT NULL,
    daily_video_count INT NULL,
    ingested_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

