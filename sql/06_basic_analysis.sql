-- 06：平台内容生态总览与日趋势。
USE bilibili_analysis;

-- 6.1 平台总览：LEFT JOIN 保留尚未产生事实记录的视频。
SELECT
    COUNT(DISTINCT v.video_id) AS video_count,
    COUNT(DISTINCT v.creator_id) AS creator_count,
    COUNT(DISTINCT v.category_id) AS category_count,
    SUM(COALESCE(latest.cumulative_views, 0)) AS total_views,
    SUM(COALESCE(latest.cumulative_likes, 0)) AS total_likes,
    SUM(COALESCE(latest.cumulative_coins, 0)) AS total_coins,
    SUM(COALESCE(latest.cumulative_favorites, 0)) AS total_favorites,
    SUM(COALESCE(latest.cumulative_comments, 0)) AS total_comments,
    SUM(COALESCE(latest.cumulative_danmaku, 0)) AS total_danmaku,
    SUM(COALESCE(latest.cumulative_shares, 0)) AS total_shares,
    ROUND(
        SUM(COALESCE(latest.cumulative_likes, 0) + COALESCE(latest.cumulative_coins, 0)
            + COALESCE(latest.cumulative_favorites, 0) + COALESCE(latest.cumulative_comments, 0)
            + COALESCE(latest.cumulative_danmaku, 0) + COALESCE(latest.cumulative_shares, 0))
        / NULLIF(SUM(COALESCE(latest.cumulative_views, 0)), 0),
        6
    ) AS overall_interaction_rate
FROM dim_video AS v
LEFT JOIN (
    SELECT fact.*
    FROM fact_video_daily AS fact
    INNER JOIN (
        SELECT video_id, MAX(date_key) AS latest_date_key
        FROM fact_video_daily
        GROUP BY video_id
    ) AS last_day
      ON fact.video_id = last_day.video_id
     AND fact.date_key = last_day.latest_date_key
) AS latest
  ON v.video_id = latest.video_id;

-- 6.2 平台日趋势：LAG 计算环比，LEAD 标记次日变化。
WITH daily_platform AS (
    SELECT
        d.full_date,
        SUM(f.daily_views) AS daily_views,
        SUM(f.daily_likes + f.daily_coins + f.daily_favorites
            + f.daily_comments + f.daily_danmaku + f.daily_shares) AS daily_interactions
    FROM fact_video_daily AS f
    INNER JOIN dim_date AS d ON f.date_key = d.date_key
    GROUP BY d.full_date
), compared AS (
    SELECT
        full_date,
        daily_views,
        daily_interactions,
        LAG(daily_views) OVER (ORDER BY full_date) AS previous_day_views,
        LEAD(daily_views) OVER (ORDER BY full_date) AS next_day_views
    FROM daily_platform
)
SELECT
    full_date,
    daily_views,
    daily_interactions,
    ROUND((daily_views - previous_day_views) / NULLIF(previous_day_views, 0), 6) AS view_day_over_day_rate,
    CASE
        WHEN next_day_views > daily_views THEN '次日上升'
        WHEN next_day_views < daily_views THEN '次日下降'
        ELSE '持平或无次日数据'
    END AS next_day_direction
FROM compared
ORDER BY full_date;

