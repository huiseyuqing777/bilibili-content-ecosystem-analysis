-- 05：正式层数据质量检查。视图每行是一项检查，failed_rows=0 时通过。
USE bilibili_analysis;

CREATE OR REPLACE VIEW vw_data_quality_report AS
SELECT
    'dim_creator_pk_unique' AS check_name,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status,
    COUNT(*) AS failed_rows,
    'dim_creator.creator_id 不重复' AS description
FROM (
    SELECT creator_id FROM dim_creator GROUP BY creator_id HAVING COUNT(*) > 1
) AS failures
UNION ALL
SELECT
    'dim_video_pk_unique',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    'dim_video.video_id 不重复'
FROM (
    SELECT video_id FROM dim_video GROUP BY video_id HAVING COUNT(*) > 1
) AS failures
UNION ALL
SELECT
    'fact_video_daily_pk_unique',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    'fact_video_daily 联合主键不重复'
FROM (
    SELECT video_id, date_key
    FROM fact_video_daily
    GROUP BY video_id, date_key
    HAVING COUNT(*) > 1
) AS failures
UNION ALL
SELECT
    'video_foreign_keys_match',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    '视频的创作者和分区外键均可匹配'
FROM dim_video AS v
LEFT JOIN dim_creator AS c ON v.creator_id = c.creator_id
LEFT JOIN dim_category AS g ON v.category_id = g.category_id
WHERE c.creator_id IS NULL OR g.category_id IS NULL
UNION ALL
SELECT
    'fact_foreign_keys_match',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    '视频日事实的视频和日期外键均可匹配'
FROM fact_video_daily AS f
LEFT JOIN dim_video AS v ON f.video_id = v.video_id
LEFT JOIN dim_date AS d ON f.date_key = d.date_key
WHERE v.video_id IS NULL OR d.date_key IS NULL
UNION ALL
SELECT
    'video_metrics_nonnegative',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    '播放和互动指标全部非负'
FROM fact_video_daily
WHERE daily_views < 0 OR daily_likes < 0 OR daily_coins < 0
   OR daily_favorites < 0 OR daily_comments < 0 OR daily_danmaku < 0 OR daily_shares < 0
UNION ALL
SELECT
    'interactions_within_views',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    '任一单项互动量不超过当日播放量'
FROM fact_video_daily
WHERE daily_likes > daily_views OR daily_coins > daily_views
   OR daily_favorites > daily_views OR daily_comments > daily_views
   OR daily_danmaku > daily_views OR daily_shares > daily_views
UNION ALL
SELECT
    'cumulative_views_monotonic',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    '累计播放量按视频和日期单调不下降'
FROM (
    SELECT
        video_id,
        date_key,
        cumulative_views,
        LAG(cumulative_views) OVER (PARTITION BY video_id ORDER BY date_key) AS previous_views
    FROM fact_video_daily
) AS sequenced
WHERE cumulative_views < previous_views
UNION ALL
SELECT
    'creator_followers_monotonic',
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*),
    '创作者粉丝数按日期单调不下降'
FROM (
    SELECT
        creator_id,
        date_key,
        follower_count,
        LAG(follower_count) OVER (PARTITION BY creator_id ORDER BY date_key) AS previous_followers
    FROM fact_creator_daily
) AS sequenced
WHERE follower_count < previous_followers;

-- 直接查看质量报告。
SELECT * FROM vw_data_quality_report ORDER BY check_name;

