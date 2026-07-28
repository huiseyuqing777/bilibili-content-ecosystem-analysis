-- 08：视频生命周期、衰减、移动平均和关键里程碑。
USE bilibili_analysis;

-- 8.1 使用累计播放的 LAG 反推每日新增播放，并计算 7 日移动平均。
WITH sequenced AS (
    SELECT
        f.video_id,
        d.full_date,
        f.days_since_publish,
        f.cumulative_views,
        LAG(f.cumulative_views, 1, 0) OVER (
            PARTITION BY f.video_id ORDER BY d.full_date
        ) AS previous_cumulative_views
    FROM fact_video_daily AS f
    INNER JOIN dim_date AS d ON f.date_key = d.date_key
)
SELECT
    video_id,
    full_date,
    days_since_publish,
    cumulative_views - previous_cumulative_views AS calculated_daily_views,
    ROUND(
        AVG(cumulative_views - previous_cumulative_views) OVER (
            PARTITION BY video_id ORDER BY full_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ),
        2
    ) AS views_7d_moving_average
FROM sequenced
ORDER BY video_id, full_date;

-- 8.2 第 1、3、7、14、30 天累计表现（条件聚合）。
SELECT
    v.video_id,
    v.creator_id,
    v.category_id,
    MAX(CASE WHEN f.days_since_publish = 1 THEN f.cumulative_views END) AS day_1_views,
    MAX(CASE WHEN f.days_since_publish = 3 THEN f.cumulative_views END) AS day_3_views,
    MAX(CASE WHEN f.days_since_publish = 7 THEN f.cumulative_views END) AS day_7_views,
    MAX(CASE WHEN f.days_since_publish = 14 THEN f.cumulative_views END) AS day_14_views,
    MAX(CASE WHEN f.days_since_publish = 30 THEN f.cumulative_views END) AS day_30_views,
    MAX(CASE WHEN f.days_since_publish = 7 THEN f.cumulative_likes END)
      / NULLIF(MAX(CASE WHEN f.days_since_publish = 7 THEN f.cumulative_views END), 0) AS day_7_like_rate
FROM dim_video AS v
LEFT JOIN fact_video_daily AS f ON v.video_id = f.video_id
GROUP BY v.video_id, v.creator_id, v.category_id;

-- 8.3 达到当前最终播放量 50% 所需天数。
WITH final_views AS (
    SELECT video_id, MAX(cumulative_views) AS final_cumulative_views
    FROM fact_video_daily
    GROUP BY video_id
), reached AS (
    SELECT
        f.video_id,
        MIN(CASE
            WHEN f.cumulative_views >= final.final_cumulative_views * 0.5
            THEN f.days_since_publish
        END) AS lifecycle_50_days
    FROM fact_video_daily AS f
    INNER JOIN final_views AS final ON f.video_id = final.video_id
    GROUP BY f.video_id
)
SELECT
    v.video_id,
    c.category_name,
    final.final_cumulative_views,
    reached.lifecycle_50_days
FROM dim_video AS v
INNER JOIN dim_category AS c ON v.category_id = c.category_id
LEFT JOIN final_views AS final ON v.video_id = final.video_id
LEFT JOIN reached ON v.video_id = reached.video_id
ORDER BY final.final_cumulative_views DESC;

-- 8.4 LEAD 识别次日播放反弹，可辅助发现二次传播。
SELECT
    f.video_id,
    d.full_date,
    f.daily_views,
    LEAD(f.daily_views) OVER (PARTITION BY f.video_id ORDER BY d.full_date) AS next_day_views,
    CASE
        WHEN LEAD(f.daily_views) OVER (PARTITION BY f.video_id ORDER BY d.full_date) > f.daily_views * 1.5
        THEN 1 ELSE 0
    END AS is_next_day_rebound
FROM fact_video_daily AS f
INNER JOIN dim_date AS d ON f.date_key = d.date_key;

