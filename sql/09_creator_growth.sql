-- 09：创作者粉丝增长、投稿频率、单条表现和爆款率。
USE bilibili_analysis;

-- 9.1 粉丝每日增长与增长率；保留 LAG 结果用于核验已存日增长。
WITH follower_sequence AS (
    SELECT
        f.creator_id,
        d.full_date,
        f.follower_count,
        f.daily_follower_growth,
        LAG(f.follower_count) OVER (
            PARTITION BY f.creator_id ORDER BY d.full_date
        ) AS previous_followers
    FROM fact_creator_daily AS f
    INNER JOIN dim_date AS d ON f.date_key = d.date_key
)
SELECT
    creator_id,
    full_date,
    follower_count,
    daily_follower_growth,
    follower_count - previous_followers AS calculated_growth,
    ROUND((follower_count - previous_followers) / NULLIF(previous_followers, 0), 6) AS follower_growth_rate
FROM follower_sequence
ORDER BY creator_id, full_date;

-- 9.2 创作者月均投稿频率、平均单条播放和爆款率。
-- 爆款定义：视频最终播放量位于所属分区前 10%。
WITH video_final AS (
    SELECT
        v.video_id,
        v.creator_id,
        v.category_id,
        DATE(v.publish_time) AS publish_date,
        MAX(f.cumulative_views) AS final_views
    FROM dim_video AS v
    LEFT JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.video_id, v.creator_id, v.category_id, DATE(v.publish_time)
), ranked_video AS (
    SELECT
        *,
        PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY final_views) AS category_percent_rank
    FROM video_final
), creator_summary AS (
    SELECT
        creator_id,
        COUNT(*) AS video_count,
        AVG(final_views) AS average_views_per_video,
        SUM(CASE WHEN category_percent_rank >= 0.90 THEN 1 ELSE 0 END) AS breakout_video_count,
        TIMESTAMPDIFF(MONTH, MIN(publish_date), MAX(publish_date)) + 1 AS active_months
    FROM ranked_video
    GROUP BY creator_id
)
SELECT
    c.creator_id,
    c.creator_name,
    s.video_count,
    ROUND(s.video_count / NULLIF(s.active_months, 0), 4) AS monthly_posting_frequency,
    ROUND(s.average_views_per_video, 2) AS average_views_per_video,
    s.breakout_video_count,
    ROUND(s.breakout_video_count / NULLIF(s.video_count, 0), 6) AS breakout_rate,
    DENSE_RANK() OVER (ORDER BY s.average_views_per_video DESC) AS average_view_rank
FROM dim_creator AS c
INNER JOIN creator_summary AS s ON c.creator_id = s.creator_id
ORDER BY average_view_rank;

-- 9.3 首次达到 1 万粉丝所需天数；未达到者结果为 NULL。
WITH threshold_date AS (
    SELECT
        f.creator_id,
        MIN(CASE WHEN f.follower_count >= 10000 THEN d.full_date END) AS first_10k_date,
        MIN(d.full_date) AS observation_start
    FROM fact_creator_daily AS f
    INNER JOIN dim_date AS d ON f.date_key = d.date_key
    GROUP BY f.creator_id
)
SELECT
    c.creator_id,
    c.creator_name,
    t.first_10k_date,
    CASE
        WHEN t.first_10k_date IS NULL THEN NULL
        ELSE DATEDIFF(t.first_10k_date, GREATEST(c.created_at, t.observation_start))
    END AS days_to_10k_followers
FROM dim_creator AS c
LEFT JOIN threshold_date AS t ON c.creator_id = t.creator_id
ORDER BY days_to_10k_followers;

