-- 02：创建正式星型模型。主键在本文件定义，外键和查询索引在 03 文件定义。
USE bilibili_analysis;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS fact_video_daily;
DROP TABLE IF EXISTS fact_creator_daily;
DROP TABLE IF EXISTS dim_video;
DROP TABLE IF EXISTS dim_creator;
DROP TABLE IF EXISTS dim_category;
DROP TABLE IF EXISTS dim_date;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE dim_date (
    date_key INT NOT NULL,
    full_date DATE NOT NULL,
    year SMALLINT NOT NULL,
    quarter TINYINT NOT NULL,
    month TINYINT NOT NULL,
    month_start DATE NOT NULL,
    week_of_year TINYINT NOT NULL,
    day_of_month TINYINT NOT NULL,
    day_of_week TINYINT NOT NULL,
    is_weekend TINYINT(1) NOT NULL,
    PRIMARY KEY (date_key),
    UNIQUE KEY uk_dim_date_full_date (full_date)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE dim_category (
    category_id BIGINT NOT NULL,
    category_name VARCHAR(100) NOT NULL,
    parent_category VARCHAR(100) NOT NULL,
    view_multiplier DECIMAL(10,4) NOT NULL,
    interaction_multiplier DECIMAL(10,4) NOT NULL,
    PRIMARY KEY (category_id),
    UNIQUE KEY uk_dim_category_name (category_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE dim_creator (
    creator_id VARCHAR(32) NOT NULL,
    creator_name VARCHAR(255) NOT NULL,
    created_at DATE NOT NULL,
    primary_category_id BIGINT NOT NULL,
    initial_followers BIGINT UNSIGNED NOT NULL,
    creator_level TINYINT UNSIGNED NOT NULL,
    is_verified TINYINT(1) NOT NULL,
    PRIMARY KEY (creator_id),
    CONSTRAINT chk_creator_level CHECK (creator_level BETWEEN 0 AND 6),
    CONSTRAINT chk_creator_verified CHECK (is_verified IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE dim_video (
    video_id VARCHAR(32) NOT NULL,
    creator_id VARCHAR(32) NOT NULL,
    category_id BIGINT NOT NULL,
    title VARCHAR(500) NOT NULL,
    publish_time DATETIME NOT NULL,
    duration_seconds INT UNSIGNED NOT NULL,
    content_quality_score DECIMAL(6,4) NOT NULL,
    is_breakout TINYINT(1) NOT NULL,
    PRIMARY KEY (video_id),
    CONSTRAINT chk_video_duration CHECK (duration_seconds BETWEEN 1 AND 86400),
    CONSTRAINT chk_video_quality CHECK (content_quality_score BETWEEN 0 AND 1),
    CONSTRAINT chk_video_breakout CHECK (is_breakout IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE fact_video_daily (
    video_id VARCHAR(32) NOT NULL,
    date_key INT NOT NULL,
    days_since_publish SMALLINT UNSIGNED NOT NULL,
    daily_views BIGINT UNSIGNED NOT NULL,
    daily_likes BIGINT UNSIGNED NOT NULL,
    daily_coins BIGINT UNSIGNED NOT NULL,
    daily_favorites BIGINT UNSIGNED NOT NULL,
    daily_comments BIGINT UNSIGNED NOT NULL,
    daily_danmaku BIGINT UNSIGNED NOT NULL,
    daily_shares BIGINT UNSIGNED NOT NULL,
    cumulative_views BIGINT UNSIGNED NOT NULL,
    cumulative_likes BIGINT UNSIGNED NOT NULL,
    cumulative_coins BIGINT UNSIGNED NOT NULL,
    cumulative_favorites BIGINT UNSIGNED NOT NULL,
    cumulative_comments BIGINT UNSIGNED NOT NULL,
    cumulative_danmaku BIGINT UNSIGNED NOT NULL,
    cumulative_shares BIGINT UNSIGNED NOT NULL,
    PRIMARY KEY (video_id, date_key),
    CONSTRAINT chk_video_daily_nonnegative CHECK (
        daily_likes <= daily_views
        AND daily_coins <= daily_views
        AND daily_favorites <= daily_views
        AND daily_comments <= daily_views
        AND daily_danmaku <= daily_views
        AND daily_shares <= daily_views
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE fact_creator_daily (
    creator_id VARCHAR(32) NOT NULL,
    date_key INT NOT NULL,
    follower_count BIGINT UNSIGNED NOT NULL,
    daily_follower_growth BIGINT UNSIGNED NOT NULL,
    daily_video_count INT UNSIGNED NOT NULL,
    PRIMARY KEY (creator_id, date_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

