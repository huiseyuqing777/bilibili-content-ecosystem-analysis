-- 13：创建 Power BI 使用的稳定分析视图。导出脚本中的视图名与此文件一一对应。
USE bilibili_analysis;

CREATE OR REPLACE VIEW vw_platform_overview AS
WITH latest_video AS (
    SELECT
        f.*,
        ROW_NUMBER() OVER (PARTITION BY f.video_id ORDER BY f.date_key DESC) AS row_num
    FROM fact_video_daily AS f
)
SELECT
    COUNT(DISTINCT v.video_id) AS video_count,
    COUNT(DISTINCT v.creator_id) AS creator_count,
    COUNT(DISTINCT v.category_id) AS category_count,
    MIN(DATE(v.publish_time)) AS earliest_publish_date,
    MAX(DATE(v.publish_time)) AS latest_publish_date,
    SUM(COALESCE(l.cumulative_views, 0)) AS total_views,
    SUM(COALESCE(l.cumulative_likes, 0)) AS total_likes,
    SUM(COALESCE(l.cumulative_coins, 0)) AS total_coins,
    SUM(COALESCE(l.cumulative_favorites, 0)) AS total_favorites,
    SUM(COALESCE(l.cumulative_comments, 0)) AS total_comments,
    SUM(COALESCE(l.cumulative_danmaku, 0)) AS total_danmaku,
    SUM(COALESCE(l.cumulative_shares, 0)) AS total_shares,
    ROUND(AVG(COALESCE(l.cumulative_views, 0)), 2) AS average_views_per_video,
    ROUND(
        SUM(COALESCE(l.cumulative_likes, 0) + COALESCE(l.cumulative_coins, 0)
            + COALESCE(l.cumulative_favorites, 0) + COALESCE(l.cumulative_comments, 0)
            + COALESCE(l.cumulative_danmaku, 0) + COALESCE(l.cumulative_shares, 0))
        / NULLIF(SUM(COALESCE(l.cumulative_views, 0)), 0),
        6
    ) AS comprehensive_interaction_rate
FROM dim_video AS v
LEFT JOIN latest_video AS l ON v.video_id = l.video_id AND l.row_num = 1;

CREATE OR REPLACE VIEW vw_category_performance AS
WITH latest_video AS (
    SELECT
        f.*,
        ROW_NUMBER() OVER (PARTITION BY f.video_id ORDER BY f.date_key DESC) AS row_num
    FROM fact_video_daily AS f
), category_base AS (
    SELECT
        c.category_id,
        c.category_name,
        c.parent_category,
        COUNT(DISTINCT v.video_id) AS video_count,
        COUNT(DISTINCT v.creator_id) AS creator_count,
        SUM(COALESCE(l.cumulative_views, 0)) AS total_views,
        AVG(COALESCE(l.cumulative_views, 0)) AS average_views,
        SUM(COALESCE(l.cumulative_likes, 0)) AS likes,
        SUM(COALESCE(l.cumulative_coins, 0)) AS coins,
        SUM(COALESCE(l.cumulative_favorites, 0)) AS favorites,
        SUM(COALESCE(l.cumulative_comments, 0)) AS comments,
        SUM(COALESCE(l.cumulative_danmaku, 0)) AS danmaku,
        SUM(COALESCE(l.cumulative_shares, 0)) AS shares
    FROM dim_category AS c
    LEFT JOIN dim_video AS v ON c.category_id = v.category_id
    LEFT JOIN latest_video AS l ON v.video_id = l.video_id AND l.row_num = 1
    GROUP BY c.category_id, c.category_name, c.parent_category
), category_share AS (
    SELECT
        *,
        video_count / NULLIF(SUM(video_count) OVER (), 0) AS supply_share,
        total_views / NULLIF(SUM(total_views) OVER (), 0) AS view_share,
        (likes + coins + favorites + comments + danmaku + shares)
          / NULLIF(SUM(likes + coins + favorites + comments + danmaku + shares) OVER (), 0)
          AS interaction_share
    FROM category_base
)
SELECT
    category_id,
    category_name,
    parent_category,
    video_count,
    creator_count,
    total_views,
    ROUND(average_views, 2) AS average_views,
    ROUND(likes / NULLIF(total_views, 0), 6) AS like_rate,
    ROUND(coins / NULLIF(total_views, 0), 6) AS coin_rate,
    ROUND(favorites / NULLIF(total_views, 0), 6) AS favorite_rate,
    ROUND(comments / NULLIF(total_views, 0), 6) AS comment_rate,
    ROUND(danmaku / NULLIF(total_views, 0), 6) AS danmaku_rate,
    ROUND(shares / NULLIF(total_views, 0), 6) AS share_rate,
    ROUND((likes + coins + favorites + comments + danmaku + shares)
          / NULLIF(total_views, 0), 6) AS comprehensive_interaction_rate,
    ROUND(supply_share, 6) AS supply_share,
    ROUND(view_share, 6) AS view_share,
    ROUND(interaction_share, 6) AS interaction_share,
    ROUND((0.7 * view_share + 0.3 * interaction_share) / NULLIF(supply_share, 0), 6)
      AS content_opportunity_index,
    ROUND(view_share - supply_share, 6) AS demand_supply_gap
FROM category_share;

CREATE OR REPLACE VIEW vw_video_lifecycle AS
WITH final_video AS (
    SELECT video_id, MAX(cumulative_views) AS final_views
    FROM fact_video_daily
    GROUP BY video_id
), sequenced AS (
    SELECT
        f.video_id,
        f.date_key,
        f.days_since_publish,
        f.daily_views,
        f.cumulative_views,
        f.cumulative_likes,
        f.cumulative_coins,
        f.cumulative_favorites,
        f.cumulative_comments,
        f.cumulative_danmaku,
        f.cumulative_shares,
        AVG(f.daily_views) OVER (
            PARTITION BY f.video_id ORDER BY f.date_key
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS views_7d_moving_average,
        LAG(f.daily_views) OVER (PARTITION BY f.video_id ORDER BY f.date_key) AS previous_daily_views,
        LEAD(f.daily_views) OVER (PARTITION BY f.video_id ORDER BY f.date_key) AS next_daily_views
    FROM fact_video_daily AS f
), enriched AS (
    SELECT
        s.*,
        final.final_views,
        MIN(CASE WHEN s.cumulative_views >= final.final_views * 0.5
                 THEN s.days_since_publish END)
          OVER (PARTITION BY s.video_id) AS lifecycle_50_days
    FROM sequenced AS s
    INNER JOIN final_video AS final ON s.video_id = final.video_id
)
SELECT
    e.video_id,
    v.title,
    v.creator_id,
    v.category_id,
    c.category_name,
    DATE(v.publish_time) AS publish_date,
    d.full_date AS stat_date,
    e.days_since_publish,
    e.daily_views,
    e.cumulative_views,
    ROUND(e.views_7d_moving_average, 2) AS views_7d_moving_average,
    e.previous_daily_views,
    e.next_daily_views,
    e.final_views,
    e.lifecycle_50_days,
    ROUND(
        (e.cumulative_likes + e.cumulative_coins + e.cumulative_favorites
         + e.cumulative_comments + e.cumulative_danmaku + e.cumulative_shares)
        / NULLIF(e.cumulative_views, 0),
        6
    ) AS cumulative_interaction_rate,
    CASE
        WHEN e.next_daily_views > e.daily_views * 1.5 THEN 1 ELSE 0
    END AS is_next_day_rebound
FROM enriched AS e
INNER JOIN dim_video AS v ON e.video_id = v.video_id
INNER JOIN dim_category AS c ON v.category_id = c.category_id
INNER JOIN dim_date AS d ON e.date_key = d.date_key;

CREATE OR REPLACE VIEW vw_creator_performance AS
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
), video_ranked AS (
    SELECT
        *,
        PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY final_views) AS category_percent_rank
    FROM video_final
), creator_video AS (
    SELECT
        creator_id,
        COUNT(*) AS video_count,
        SUM(COALESCE(final_views, 0)) AS total_views,
        AVG(COALESCE(final_views, 0)) AS average_views_per_video,
        SUM(CASE WHEN category_percent_rank >= 0.90 THEN 1 ELSE 0 END) AS breakout_video_count,
        TIMESTAMPDIFF(MONTH, MIN(publish_date), MAX(publish_date)) + 1 AS active_months
    FROM video_ranked
    GROUP BY creator_id
), follower_ranked AS (
    SELECT
        f.creator_id,
        f.follower_count,
        f.date_key,
        ROW_NUMBER() OVER (PARTITION BY f.creator_id ORDER BY f.date_key DESC) AS row_num
    FROM fact_creator_daily AS f
), threshold_date AS (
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
    c.primary_category_id,
    category.category_name AS primary_category_name,
    c.initial_followers,
    latest.follower_count AS latest_followers,
    latest.follower_count - c.initial_followers AS follower_growth,
    ROUND((latest.follower_count - c.initial_followers) / NULLIF(c.initial_followers, 0), 6)
      AS follower_growth_rate,
    cv.video_count,
    cv.total_views,
    ROUND(cv.average_views_per_video, 2) AS average_views_per_video,
    ROUND(cv.video_count / NULLIF(cv.active_months, 0), 4) AS monthly_posting_frequency,
    cv.breakout_video_count,
    ROUND(cv.breakout_video_count / NULLIF(cv.video_count, 0), 6) AS breakout_rate,
    threshold_date.first_10k_date,
    CASE
        WHEN threshold_date.first_10k_date IS NULL THEN NULL
        ELSE DATEDIFF(
            threshold_date.first_10k_date,
            GREATEST(c.created_at, threshold_date.observation_start)
        )
    END AS days_to_10k_followers,
    RANK() OVER (ORDER BY cv.total_views DESC) AS platform_view_rank
FROM dim_creator AS c
INNER JOIN creator_video AS cv ON c.creator_id = cv.creator_id
LEFT JOIN follower_ranked AS latest ON c.creator_id = latest.creator_id AND latest.row_num = 1
LEFT JOIN threshold_date ON c.creator_id = threshold_date.creator_id
INNER JOIN dim_category AS category ON c.primary_category_id = category.category_id;

CREATE OR REPLACE VIEW vw_creator_cohort AS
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
    ROUND(AVG((month_end_followers - baseline_followers)
              / NULLIF(baseline_followers, 0)), 6) AS average_follower_growth_rate
FROM cohort_detail
GROUP BY cohort_month, cohort_age_month;

CREATE OR REPLACE VIEW vw_ecosystem_concentration AS
WITH creator_views AS (
    SELECT v.creator_id, SUM(f.daily_views) AS total_views
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.creator_id
), platform_ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (ORDER BY total_views DESC) AS row_num,
        COUNT(*) OVER () AS creator_count,
        SUM(total_views) OVER () AS platform_views
    FROM creator_views
), head_contribution AS (
    SELECT
        SUM(CASE WHEN row_num <= CEIL(creator_count * 0.01) THEN total_views ELSE 0 END)
          / NULLIF(MAX(platform_views), 0) AS top_1_creator_contribution_rate,
        SUM(CASE WHEN row_num <= CEIL(creator_count * 0.05) THEN total_views ELSE 0 END)
          / NULLIF(MAX(platform_views), 0) AS top_5_creator_contribution_rate,
        SUM(CASE WHEN row_num <= CEIL(creator_count * 0.10) THEN total_views ELSE 0 END)
          / NULLIF(MAX(platform_views), 0) AS top_10_creator_contribution_rate
    FROM platform_ranked
), creator_category_views AS (
    SELECT v.category_id, v.creator_id, SUM(f.daily_views) AS creator_views
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.category_id, v.creator_id
), category_shares AS (
    SELECT
        *,
        creator_views / NULLIF(SUM(creator_views) OVER (PARTITION BY category_id), 0) AS view_share
    FROM creator_category_views
), category_hhi AS (
    SELECT category_id, SUM(POW(view_share, 2)) AS hhi
    FROM category_shares
    GROUP BY category_id
)
SELECT
    c.category_id,
    c.category_name,
    ROUND(h.hhi, 6) AS hhi,
    CASE
        WHEN h.hhi >= 0.25 THEN '高度集中'
        WHEN h.hhi >= 0.15 THEN '中度集中'
        ELSE '竞争分散'
    END AS concentration_level,
    ROUND(head.top_1_creator_contribution_rate, 6) AS top_1_creator_contribution_rate,
    ROUND(head.top_5_creator_contribution_rate, 6) AS top_5_creator_contribution_rate,
    ROUND(head.top_10_creator_contribution_rate, 6) AS top_10_creator_contribution_rate
FROM category_hhi AS h
INNER JOIN dim_category AS c ON h.category_id = c.category_id
CROSS JOIN head_contribution AS head;

CREATE OR REPLACE VIEW vw_content_matrix AS
WITH video_final AS (
    SELECT
        v.video_id,
        v.title,
        v.creator_id,
        v.category_id,
        MAX(f.cumulative_views) AS final_views,
        MAX(f.cumulative_likes + f.cumulative_coins + f.cumulative_favorites
            + f.cumulative_comments + f.cumulative_danmaku + f.cumulative_shares)
          / NULLIF(MAX(f.cumulative_views), 0) AS comprehensive_interaction_rate
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.video_id, v.title, v.creator_id, v.category_id
), scored AS (
    SELECT
        *,
        PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY final_views) AS view_percent_rank,
        PERCENT_RANK() OVER (
            PARTITION BY category_id ORDER BY comprehensive_interaction_rate
        ) AS interaction_percent_rank
    FROM video_final
)
SELECT
    s.video_id,
    s.title,
    s.creator_id,
    s.category_id,
    c.category_name,
    s.final_views,
    ROUND(s.comprehensive_interaction_rate, 6) AS comprehensive_interaction_rate,
    ROUND(s.view_percent_rank, 6) AS view_percent_rank,
    ROUND(s.interaction_percent_rank, 6) AS interaction_percent_rank,
    CASE
        WHEN s.view_percent_rank >= 0.5 AND s.interaction_percent_rank >= 0.5
          THEN '高播放-高互动'
        WHEN s.view_percent_rank >= 0.5 AND s.interaction_percent_rank < 0.5
          THEN '高播放-低互动'
        WHEN s.view_percent_rank < 0.5 AND s.interaction_percent_rank >= 0.5
          THEN '低播放-高互动'
        ELSE '低播放-低互动'
    END AS content_quadrant,
    DENSE_RANK() OVER (PARTITION BY s.category_id ORDER BY s.final_views DESC) AS category_view_rank
FROM scored AS s
INNER JOIN dim_category AS c ON s.category_id = c.category_id;

