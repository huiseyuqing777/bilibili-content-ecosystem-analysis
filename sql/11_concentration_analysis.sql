-- 11：头部贡献率、分区 HHI 与分区 Top 10。
USE bilibili_analysis;

-- 11.1 头部 1%、5%、10% 创作者的播放量贡献率。
WITH creator_views AS (
    SELECT
        v.creator_id,
        SUM(f.daily_views) AS total_views
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.creator_id
), ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (ORDER BY total_views DESC) AS row_num,
        COUNT(*) OVER () AS creator_count,
        SUM(total_views) OVER () AS platform_views,
        NTILE(100) OVER (ORDER BY total_views DESC) AS percentile_bucket
    FROM creator_views
)
SELECT
    'top_1_percent' AS segment,
    SUM(CASE WHEN row_num <= CEIL(creator_count * 0.01) THEN total_views ELSE 0 END)
      / NULLIF(MAX(platform_views), 0) AS view_contribution_rate
FROM ranked
UNION ALL
SELECT
    'top_5_percent',
    SUM(CASE WHEN row_num <= CEIL(creator_count * 0.05) THEN total_views ELSE 0 END)
      / NULLIF(MAX(platform_views), 0)
FROM ranked
UNION ALL
SELECT
    'top_10_percent',
    SUM(CASE WHEN row_num <= CEIL(creator_count * 0.10) THEN total_views ELSE 0 END)
      / NULLIF(MAX(platform_views), 0)
FROM ranked;

-- 11.2 各分区 HHI：创作者在分区播放份额平方和，越接近 1 越集中。
WITH creator_category_views AS (
    SELECT
        v.category_id,
        v.creator_id,
        SUM(f.daily_views) AS creator_views
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.category_id, v.creator_id
), shares AS (
    SELECT
        *,
        creator_views / NULLIF(SUM(creator_views) OVER (PARTITION BY category_id), 0) AS view_share
    FROM creator_category_views
)
SELECT
    c.category_id,
    c.category_name,
    ROUND(SUM(POW(s.view_share, 2)), 6) AS hhi,
    CASE
        WHEN SUM(POW(s.view_share, 2)) >= 0.25 THEN '高度集中'
        WHEN SUM(POW(s.view_share, 2)) >= 0.15 THEN '中度集中'
        ELSE '竞争分散'
    END AS concentration_level
FROM shares AS s
INNER JOIN dim_category AS c ON s.category_id = c.category_id
GROUP BY c.category_id, c.category_name
ORDER BY hhi DESC;

-- 11.3 各分区播放量前 10 视频；RANK 保留并列名次。
WITH video_views AS (
    SELECT v.category_id, v.video_id, v.title, SUM(f.daily_views) AS total_views
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.category_id, v.video_id, v.title
), ranked AS (
    SELECT *, RANK() OVER (PARTITION BY category_id ORDER BY total_views DESC) AS category_rank
    FROM video_views
)
SELECT c.category_name, r.video_id, r.title, r.total_views, r.category_rank
FROM ranked AS r
INNER JOIN dim_category AS c ON r.category_id = c.category_id
WHERE r.category_rank <= 10
ORDER BY c.category_id, r.category_rank;

-- 11.4 各分区播放量前 10 创作者；ROW_NUMBER 严格限制每区 10 行。
WITH creator_views AS (
    SELECT v.category_id, v.creator_id, SUM(f.daily_views) AS total_views
    FROM dim_video AS v
    INNER JOIN fact_video_daily AS f ON v.video_id = f.video_id
    GROUP BY v.category_id, v.creator_id
), ranked AS (
    SELECT *, ROW_NUMBER() OVER (
        PARTITION BY category_id ORDER BY total_views DESC, creator_id
    ) AS category_row_num
    FROM creator_views
)
SELECT c.category_name, d.creator_id, d.creator_name, r.total_views, r.category_row_num
FROM ranked AS r
INNER JOIN dim_category AS c ON r.category_id = c.category_id
INNER JOIN dim_creator AS d ON r.creator_id = d.creator_id
WHERE r.category_row_num <= 10
ORDER BY c.category_id, r.category_row_num;

