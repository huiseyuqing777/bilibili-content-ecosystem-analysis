-- 10：以首次投稿月份为同期群，分析后续月龄的创作者成长。
USE bilibili_analysis;

WITH creator_first_post AS (
    SELECT
        creator_id,
        DATE_SUB(DATE(MIN(publish_time)), INTERVAL DAYOFMONTH(MIN(publish_time)) - 1 DAY) AS cohort_month
    FROM dim_video
    GROUP BY creator_id
), monthly_creator AS (
    SELECT
        f.creator_id,
        d.month_start AS activity_month,
        MAX(f.follower_count) AS month_end_followers,
        SUM(f.daily_follower_growth) AS monthly_follower_growth,
        SUM(f.daily_video_count) AS monthly_video_count
    FROM fact_creator_daily AS f
    INNER JOIN dim_date AS d ON f.date_key = d.date_key
    GROUP BY f.creator_id, d.month_start
), cohort_detail AS (
    SELECT
        m.creator_id,
        first_post.cohort_month,
        m.activity_month,
        TIMESTAMPDIFF(MONTH, first_post.cohort_month, m.activity_month) AS cohort_age_month,
        m.month_end_followers,
        m.monthly_follower_growth,
        m.monthly_video_count,
        FIRST_VALUE(m.month_end_followers) OVER (
            PARTITION BY m.creator_id ORDER BY m.activity_month
        ) AS baseline_followers
    FROM monthly_creator AS m
    INNER JOIN creator_first_post AS first_post ON m.creator_id = first_post.creator_id
    WHERE m.activity_month >= first_post.cohort_month
)
SELECT
    cohort_month,
    cohort_age_month,
    COUNT(DISTINCT creator_id) AS active_creator_count,
    ROUND(AVG(month_end_followers), 2) AS average_month_end_followers,
    SUM(monthly_follower_growth) AS cohort_follower_growth,
    SUM(monthly_video_count) AS cohort_video_count,
    ROUND(AVG((month_end_followers - baseline_followers) / NULLIF(baseline_followers, 0)), 6)
        AS average_follower_growth_rate
FROM cohort_detail
GROUP BY cohort_month, cohort_age_month
ORDER BY cohort_month, cohort_age_month;

