-- 04：从 staging 清洗到正式层。去重、补缺、限制异常值，并根据日增量重建累计指标。
USE bilibili_analysis;

SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE fact_video_daily;
TRUNCATE TABLE fact_creator_daily;
TRUNCATE TABLE dim_video;
TRUNCATE TABLE dim_creator;
TRUNCATE TABLE dim_category;
TRUNCATE TABLE dim_date;
SET FOREIGN_KEY_CHECKS = 1;

-- 分区维表：同一 category_id 仅保留最后导入记录。
INSERT INTO dim_category (
    category_id, category_name, parent_category, view_multiplier, interaction_multiplier
)
SELECT
    category_id,
    COALESCE(NULLIF(TRIM(category_name), ''), CONCAT('未知分区_', category_id)),
    COALESCE(NULLIF(TRIM(parent_category), ''), '未分类'),
    GREATEST(COALESCE(view_multiplier, 1.0), 0.01),
    GREATEST(COALESCE(interaction_multiplier, 1.0), 0.01)
FROM (
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY category_id ORDER BY source_row_id DESC) AS row_num
    FROM stg_category AS s
    WHERE category_id IS NOT NULL
) AS ranked
WHERE row_num = 1;

-- 创作者维表：补充缺失名称，负粉丝归零，等级和布尔值限制到合法区间。
INSERT INTO dim_creator (
    creator_id, creator_name, created_at, primary_category_id,
    initial_followers, creator_level, is_verified
)
SELECT
    s.creator_id,
    COALESCE(NULLIF(TRIM(s.creator_name), ''), CONCAT('匿名创作者_', s.creator_id)),
    COALESCE(s.created_at, CURRENT_DATE),
    COALESCE(c.category_id, (SELECT MIN(category_id) FROM dim_category)),
    GREATEST(COALESCE(s.initial_followers, 0), 0),
    LEAST(GREATEST(COALESCE(s.creator_level, 0), 0), 6),
    CASE WHEN s.is_verified = 1 THEN 1 ELSE 0 END
FROM (
    SELECT raw_creator.*,
           ROW_NUMBER() OVER (PARTITION BY creator_id ORDER BY source_row_id DESC) AS row_num
    FROM stg_creator AS raw_creator
    WHERE creator_id IS NOT NULL AND TRIM(creator_id) <> ''
) AS s
LEFT JOIN dim_category AS c
    ON s.primary_category_id = c.category_id
WHERE s.row_num = 1;

-- 视频维表：仅保留可匹配创作者的记录；分区缺失时使用创作者主分区。
INSERT INTO dim_video (
    video_id, creator_id, category_id, title, publish_time,
    duration_seconds, content_quality_score, is_breakout
)
SELECT
    s.video_id,
    s.creator_id,
    COALESCE(valid_category.category_id, creator.primary_category_id),
    COALESCE(NULLIF(TRIM(s.title), ''), CONCAT('未命名视频_', s.video_id)),
    COALESCE(s.publish_time, TIMESTAMP(creator.created_at)),
    LEAST(GREATEST(COALESCE(s.duration_seconds, 1), 1), 86400),
    LEAST(GREATEST(COALESCE(s.content_quality_score, 0.5), 0), 1),
    CASE WHEN s.is_breakout = 1 THEN 1 ELSE 0 END
FROM (
    SELECT raw_video.*,
           ROW_NUMBER() OVER (PARTITION BY video_id ORDER BY source_row_id DESC) AS row_num
    FROM stg_video AS raw_video
    WHERE video_id IS NOT NULL AND TRIM(video_id) <> ''
) AS s
INNER JOIN dim_creator AS creator
    ON s.creator_id = creator.creator_id
LEFT JOIN dim_category AS valid_category
    ON s.category_id = valid_category.category_id
WHERE s.row_num = 1;

-- 日期维表覆盖两张事实表出现的全部有效日期。
INSERT INTO dim_date (
    date_key, full_date, year, quarter, month, month_start,
    week_of_year, day_of_month, day_of_week, is_weekend
)
WITH date_source AS (
    SELECT stat_date FROM stg_video_daily WHERE stat_date IS NOT NULL
    UNION
    SELECT stat_date FROM stg_creator_daily WHERE stat_date IS NOT NULL
)
SELECT
    CAST(DATE_FORMAT(stat_date, '%Y%m%d') AS UNSIGNED),
    stat_date,
    YEAR(stat_date),
    QUARTER(stat_date),
    MONTH(stat_date),
    DATE_SUB(stat_date, INTERVAL DAYOFMONTH(stat_date) - 1 DAY),
    WEEKOFYEAR(stat_date),
    DAYOFMONTH(stat_date),
    WEEKDAY(stat_date) + 1,
    CASE WHEN WEEKDAY(stat_date) >= 5 THEN 1 ELSE 0 END
FROM date_source;

-- 视频日事实：联合键去重，单项互动截断到 [0, daily_views]，累计值由清洁日增量重算。
INSERT INTO fact_video_daily (
    video_id, date_key, days_since_publish,
    daily_views, daily_likes, daily_coins, daily_favorites,
    daily_comments, daily_danmaku, daily_shares,
    cumulative_views, cumulative_likes, cumulative_coins,
    cumulative_favorites, cumulative_comments, cumulative_danmaku, cumulative_shares
)
WITH deduplicated AS (
    SELECT raw_fact.*,
           ROW_NUMBER() OVER (
               PARTITION BY video_id, stat_date ORDER BY source_row_id DESC
           ) AS row_num
    FROM stg_video_daily AS raw_fact
    WHERE video_id IS NOT NULL AND stat_date IS NOT NULL
), normalized AS (
    SELECT
        d.video_id,
        d.stat_date,
        GREATEST(DATEDIFF(d.stat_date, DATE(v.publish_time)), 0) AS days_since_publish,
        GREATEST(COALESCE(d.daily_views, 0), 0) AS daily_views,
        GREATEST(COALESCE(d.daily_likes, 0), 0) AS raw_likes,
        GREATEST(COALESCE(d.daily_coins, 0), 0) AS raw_coins,
        GREATEST(COALESCE(d.daily_favorites, 0), 0) AS raw_favorites,
        GREATEST(COALESCE(d.daily_comments, 0), 0) AS raw_comments,
        GREATEST(COALESCE(d.daily_danmaku, 0), 0) AS raw_danmaku,
        GREATEST(COALESCE(d.daily_shares, 0), 0) AS raw_shares
    FROM deduplicated AS d
    INNER JOIN dim_video AS v ON d.video_id = v.video_id
    WHERE d.row_num = 1 AND d.stat_date >= DATE(v.publish_time)
), clamped AS (
    SELECT
        video_id,
        stat_date,
        days_since_publish,
        daily_views,
        LEAST(raw_likes, daily_views) AS daily_likes,
        LEAST(raw_coins, daily_views) AS daily_coins,
        LEAST(raw_favorites, daily_views) AS daily_favorites,
        LEAST(raw_comments, daily_views) AS daily_comments,
        LEAST(raw_danmaku, daily_views) AS daily_danmaku,
        LEAST(raw_shares, daily_views) AS daily_shares
    FROM normalized
)
SELECT
    video_id,
    CAST(DATE_FORMAT(stat_date, '%Y%m%d') AS UNSIGNED),
    days_since_publish,
    daily_views,
    daily_likes,
    daily_coins,
    daily_favorites,
    daily_comments,
    daily_danmaku,
    daily_shares,
    SUM(daily_views) OVER video_window,
    SUM(daily_likes) OVER video_window,
    SUM(daily_coins) OVER video_window,
    SUM(daily_favorites) OVER video_window,
    SUM(daily_comments) OVER video_window,
    SUM(daily_danmaku) OVER video_window,
    SUM(daily_shares) OVER video_window
FROM clamped
WINDOW video_window AS (
    PARTITION BY video_id ORDER BY stat_date
    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
);

-- 创作者日事实：粉丝快照以历史最大值修正回退，再用 LAG 计算非负日增长。
INSERT INTO fact_creator_daily (
    creator_id, date_key, follower_count, daily_follower_growth, daily_video_count
)
WITH deduplicated AS (
    SELECT raw_fact.*,
           ROW_NUMBER() OVER (
               PARTITION BY creator_id, stat_date ORDER BY source_row_id DESC
           ) AS row_num
    FROM stg_creator_daily AS raw_fact
    WHERE creator_id IS NOT NULL AND stat_date IS NOT NULL
), monotonic AS (
    SELECT
        d.creator_id,
        d.stat_date,
        c.initial_followers,
        MAX(GREATEST(COALESCE(d.follower_count, 0), 0)) OVER (
            PARTITION BY d.creator_id ORDER BY d.stat_date
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS follower_count,
        GREATEST(COALESCE(d.daily_video_count, 0), 0) AS daily_video_count
    FROM deduplicated AS d
    INNER JOIN dim_creator AS c ON d.creator_id = c.creator_id
    WHERE d.row_num = 1
), with_previous AS (
    SELECT
        creator_id,
        stat_date,
        initial_followers,
        follower_count,
        daily_video_count,
        LAG(follower_count) OVER (PARTITION BY creator_id ORDER BY stat_date) AS previous_followers
    FROM monotonic
)
SELECT
    creator_id,
    CAST(DATE_FORMAT(stat_date, '%Y%m%d') AS UNSIGNED),
    follower_count,
    GREATEST(follower_count - COALESCE(previous_followers, initial_followers), 0),
    daily_video_count
FROM with_previous;

