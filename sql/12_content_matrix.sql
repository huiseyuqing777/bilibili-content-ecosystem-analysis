-- 12：视频“播放高低 × 互动高低”四象限及分区供需匹配。
USE bilibili_analysis;

-- 12.1 相对所属分区进行 PERCENT_RANK，50% 分位作为高低边界。
WITH video_final AS (
    SELECT
        v.video_id,
        v.title,
        v.creator_id,
        v.category_id,
        MAX(f.cumulative_views) AS final_views,
        MAX(f.cumulative_likes + f.cumulative_coins + f.cumulative_favorites
            + f.cumulative_comments + f.cumulative_danmaku + f.cumulative_shares)
          / NULLIF(MAX(f.cumulative_views), 0) AS interaction_rate
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.video_id, v.title, v.creator_id, v.category_id
), scored AS (
    SELECT
        *,
        PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY final_views) AS view_percent_rank,
        PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY interaction_rate) AS interaction_percent_rank
    FROM video_final
)
SELECT
    s.*,
    CASE
        WHEN view_percent_rank >= 0.5 AND interaction_percent_rank >= 0.5 THEN '高播放-高互动'
        WHEN view_percent_rank >= 0.5 AND interaction_percent_rank < 0.5 THEN '高播放-低互动'
        WHEN view_percent_rank < 0.5 AND interaction_percent_rank >= 0.5 THEN '低播放-高互动'
        ELSE '低播放-低互动'
    END AS content_quadrant,
    DENSE_RANK() OVER (PARTITION BY category_id ORDER BY final_views DESC) AS category_view_rank
FROM scored AS s
ORDER BY category_id, category_view_rank;

-- 12.2 分区供给与反馈缺口：正值代表播放需求份额高于内容供给份额。
WITH category_supply AS (
    SELECT category_id, COUNT(*) AS video_count
    FROM dim_video
    GROUP BY category_id
), category_feedback AS (
    SELECT v.category_id, SUM(f.daily_views) AS total_views
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.category_id
), combined AS (
    SELECT
        c.category_id,
        c.category_name,
        s.video_count,
        f.total_views,
        s.video_count / NULLIF(SUM(s.video_count) OVER (), 0) AS supply_share,
        f.total_views / NULLIF(SUM(f.total_views) OVER (), 0) AS view_share
    FROM dim_category AS c
    INNER JOIN category_supply AS s ON c.category_id = s.category_id
    INNER JOIN category_feedback AS f ON c.category_id = f.category_id
)
SELECT
    *,
    view_share - supply_share AS demand_supply_gap,
    CASE
        WHEN view_share - supply_share >= 0.02 THEN '供给不足'
        WHEN view_share - supply_share <= -0.02 THEN '供给偏多'
        ELSE '供需相对平衡'
    END AS supply_feedback_status
FROM combined
ORDER BY demand_supply_gap DESC;

