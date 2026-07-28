-- 07：分区表现、供需结构与内容机会指数。
USE bilibili_analysis;

-- 7.1 分区基础表现和六类互动率。
WITH latest_video AS (
    SELECT f.*,
           ROW_NUMBER() OVER (PARTITION BY f.video_id ORDER BY f.date_key DESC) AS row_num
    FROM fact_video_daily AS f
), category_metrics AS (
    SELECT
        c.category_id,
        c.category_name,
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
    GROUP BY c.category_id, c.category_name
)
SELECT
    *,
    ROUND(likes / NULLIF(total_views, 0), 6) AS like_rate,
    ROUND(coins / NULLIF(total_views, 0), 6) AS coin_rate,
    ROUND(favorites / NULLIF(total_views, 0), 6) AS favorite_rate,
    ROUND(comments / NULLIF(total_views, 0), 6) AS comment_rate,
    ROUND(danmaku / NULLIF(total_views, 0), 6) AS danmaku_rate,
    ROUND(shares / NULLIF(total_views, 0), 6) AS share_rate,
    ROUND((likes + coins + favorites + comments + danmaku + shares)
          / NULLIF(total_views, 0), 6) AS comprehensive_interaction_rate
FROM category_metrics
ORDER BY total_views DESC;

-- 7.2 内容供给占比、播放占比和机会指数。
-- 机会指数 > 1 表示单位供给获得的播放及互动反馈高于平台平均。
WITH latest_video AS (
    SELECT f.*,
           ROW_NUMBER() OVER (PARTITION BY f.video_id ORDER BY f.date_key DESC) AS row_num
    FROM fact_video_daily AS f
), category_aggregate AS (
    SELECT
        c.category_id,
        c.category_name,
        COUNT(v.video_id) AS video_count,
        SUM(COALESCE(l.cumulative_views, 0)) AS total_views,
        SUM(COALESCE(l.cumulative_likes, 0) + COALESCE(l.cumulative_coins, 0)
            + COALESCE(l.cumulative_favorites, 0) + COALESCE(l.cumulative_comments, 0)
            + COALESCE(l.cumulative_danmaku, 0) + COALESCE(l.cumulative_shares, 0)) AS interactions
    FROM dim_category AS c
    LEFT JOIN dim_video AS v ON c.category_id = v.category_id
    LEFT JOIN latest_video AS l ON v.video_id = l.video_id AND l.row_num = 1
    GROUP BY c.category_id, c.category_name
), shares AS (
    SELECT
        *,
        video_count / NULLIF(SUM(video_count) OVER (), 0) AS supply_share,
        total_views / NULLIF(SUM(total_views) OVER (), 0) AS view_share,
        interactions / NULLIF(SUM(interactions) OVER (), 0) AS interaction_share
    FROM category_aggregate
)
SELECT
    category_id,
    category_name,
    video_count,
    total_views,
    ROUND(supply_share, 6) AS supply_share,
    ROUND(view_share, 6) AS view_share,
    ROUND(interaction_share, 6) AS interaction_share,
    ROUND((0.7 * view_share + 0.3 * interaction_share) / NULLIF(supply_share, 0), 6) AS content_opportunity_index,
    NTILE(4) OVER (
        ORDER BY (0.7 * view_share + 0.3 * interaction_share) / NULLIF(supply_share, 0) DESC
    ) AS opportunity_quartile,
    PERCENT_RANK() OVER (ORDER BY total_views) AS view_percent_rank
FROM shares
ORDER BY content_opportunity_index DESC;

