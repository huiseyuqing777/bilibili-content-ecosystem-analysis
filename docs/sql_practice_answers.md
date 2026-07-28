# SQL 练习参考答案

答案使用 MySQL 8.0。可接受等价写法；生产环境还应结合数据量查看执行计划。

## 基础题（1—20）

### 1

```sql
SELECT category_id, category_name, parent_category
FROM dim_category ORDER BY category_id;
```

### 2

```sql
SELECT COUNT(*) AS creator_count,
       SUM(CASE WHEN is_verified = 1 THEN 1 ELSE 0 END) AS verified_count,
       SUM(CASE WHEN is_verified = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS verified_rate
FROM dim_creator;
```

### 3

```sql
SELECT c.category_id, c.category_name, COUNT(v.video_id) AS video_count
FROM dim_category c LEFT JOIN dim_video v ON c.category_id = v.category_id
GROUP BY c.category_id, c.category_name;
```

### 4

```sql
SELECT video_id, title, ROUND(duration_seconds / 60, 2) AS duration_minutes
FROM dim_video WHERE duration_seconds > 20 * 60;
```

### 5

```sql
SELECT COUNT(*) AS video_count FROM dim_video
WHERE publish_time >= '2024-01-01' AND publish_time < '2024-02-01';
```

### 6

```sql
SELECT c.creator_id, c.creator_name, COUNT(v.video_id) AS video_count
FROM dim_creator c INNER JOIN dim_video v ON c.creator_id = v.creator_id
GROUP BY c.creator_id, c.creator_name
ORDER BY video_count DESC LIMIT 10;
```

### 7

```sql
SELECT d.full_date, SUM(f.daily_views) AS daily_views
FROM fact_video_daily f INNER JOIN dim_date d ON f.date_key = d.date_key
GROUP BY d.full_date ORDER BY d.full_date;
```

### 8

```sql
SELECT AVG(daily_views) AS average_daily_views
FROM (SELECT date_key, SUM(daily_views) AS daily_views
      FROM fact_video_daily GROUP BY date_key) x;
```

### 9

```sql
WITH x AS (
  SELECT f.*, ROW_NUMBER() OVER (PARTITION BY video_id ORDER BY date_key DESC) rn
  FROM fact_video_daily f
)
SELECT video_id, date_key, cumulative_views FROM x
WHERE rn = 1 AND cumulative_views > 100000;
```

### 10

```sql
SELECT c.category_name, ROUND(AVG(v.duration_seconds) / 60, 2) AS average_minutes
FROM dim_category c LEFT JOIN dim_video v ON c.category_id = v.category_id
GROUP BY c.category_id, c.category_name;
```

### 11

```sql
SELECT c.category_name, COUNT(DISTINCT v.creator_id) AS creator_count
FROM dim_category c LEFT JOIN dim_video v ON c.category_id = v.category_id
GROUP BY c.category_id, c.category_name;
```

### 12

```sql
WITH x AS (
  SELECT f.*, ROW_NUMBER() OVER (PARTITION BY video_id ORDER BY date_key DESC) rn
  FROM fact_video_daily f
)
SELECT video_id, cumulative_likes / NULLIF(cumulative_views, 0) AS like_rate
FROM x WHERE rn = 1;
```

### 13

```sql
SELECT v.video_id, v.title
FROM dim_video v LEFT JOIN fact_video_daily f ON v.video_id = f.video_id
WHERE f.video_id IS NULL;
```

### 14

```sql
SELECT creator_id, SUM(daily_follower_growth) AS follower_growth
FROM fact_creator_daily GROUP BY creator_id;
```

### 15

```sql
SELECT DATE_FORMAT(publish_time, '%Y-%m-01') AS publish_month, COUNT(*) AS video_count
FROM dim_video GROUP BY DATE_FORMAT(publish_time, '%Y-%m-01') ORDER BY publish_month;
```

### 16

```sql
SELECT video_id, date_key, daily_views FROM fact_video_daily
ORDER BY daily_views DESC LIMIT 20;
```

### 17

```sql
SELECT c.category_name, SUM(CASE WHEN v.is_breakout = 1 THEN 1 ELSE 0 END) AS breakout_count
FROM dim_category c LEFT JOIN dim_video v ON c.category_id = v.category_id
GROUP BY c.category_id, c.category_name;
```

### 18

```sql
SELECT c.category_name, SUM(f.daily_views) AS total_views
FROM dim_category c INNER JOIN dim_video v ON c.category_id = v.category_id
INNER JOIN fact_video_daily f ON v.video_id = f.video_id
GROUP BY c.category_id, c.category_name;
```

### 19

```sql
SELECT * FROM dim_video WHERE title IS NULL OR TRIM(title) = '';
```

### 20

```sql
SELECT creator_level, COUNT(*) AS creator_count, AVG(initial_followers) AS average_initial_followers
FROM dim_creator GROUP BY creator_level ORDER BY creator_level;
```

## 进阶题（21—40）

### 21

```sql
WITH ranked AS (
  SELECT f.*, ROW_NUMBER() OVER (PARTITION BY video_id ORDER BY date_key DESC) rn
  FROM fact_video_daily f
)
SELECT * FROM ranked WHERE rn = 1;
```

### 22

```sql
WITH x AS (
  SELECT f.*, LAG(cumulative_views, 1, 0) OVER
    (PARTITION BY video_id ORDER BY date_key) AS previous_views
  FROM fact_video_daily f
)
SELECT video_id, date_key, daily_views,
       cumulative_views - previous_views AS calculated_daily_views
FROM x;
```

### 23

```sql
SELECT video_id, date_key, daily_views,
       AVG(daily_views) OVER (PARTITION BY video_id ORDER BY date_key
         ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS moving_average_7d
FROM fact_video_daily;
```

### 24

```sql
SELECT video_id,
  MAX(CASE WHEN days_since_publish = 1 THEN cumulative_views END) AS d1,
  MAX(CASE WHEN days_since_publish = 3 THEN cumulative_views END) AS d3,
  MAX(CASE WHEN days_since_publish = 7 THEN cumulative_views END) AS d7
FROM fact_video_daily GROUP BY video_id;
```

### 25

```sql
WITH final AS (
  SELECT video_id, MAX(cumulative_views) final_views
  FROM fact_video_daily GROUP BY video_id
)
SELECT f.video_id,
       MIN(CASE WHEN f.cumulative_views >= x.final_views * 0.5
                THEN f.days_since_publish END) AS lifecycle_50_days
FROM fact_video_daily f INNER JOIN final x ON f.video_id = x.video_id
GROUP BY f.video_id;
```

### 26

```sql
WITH totals AS (
  SELECT v.category_id, v.video_id, SUM(f.daily_views) total_views
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id, v.video_id
), ranked AS (
  SELECT *, RANK() OVER (PARTITION BY category_id ORDER BY total_views DESC) rnk
  FROM totals
)
SELECT * FROM ranked WHERE rnk <= 10;
```

### 27

```sql
WITH totals AS (
  SELECT v.category_id, v.creator_id, SUM(f.daily_views) total_views
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id, v.creator_id
), ranked AS (
  SELECT *, ROW_NUMBER() OVER
    (PARTITION BY category_id ORDER BY total_views DESC, creator_id) rn
  FROM totals
)
SELECT * FROM ranked WHERE rn <= 10;
```

### 28

```sql
WITH video_views AS (
  SELECT v.creator_id, v.video_id, SUM(f.daily_views) views
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.creator_id, v.video_id
), creator_average AS (
  SELECT creator_id, AVG(views) average_views FROM video_views GROUP BY creator_id
)
SELECT *, DENSE_RANK() OVER (ORDER BY average_views DESC) AS view_rank
FROM creator_average;
```

### 29

```sql
WITH x AS (
  SELECT v.creator_id, SUM(f.daily_views) total_views
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.creator_id
)
SELECT *, NTILE(10) OVER (ORDER BY total_views DESC) AS view_decile FROM x;
```

### 30

```sql
WITH x AS (
  SELECT v.category_id, v.video_id, SUM(f.daily_views) total_views
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id, v.video_id
), scored AS (
  SELECT *, PERCENT_RANK() OVER
    (PARTITION BY category_id ORDER BY total_views) AS pr
  FROM x
)
SELECT * FROM scored WHERE pr >= 0.90;
```

### 31

```sql
WITH x AS (
  SELECT v.category_id, COUNT(DISTINCT v.video_id) video_count,
         SUM(f.daily_views) total_views
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id
)
SELECT *, video_count / NULLIF(SUM(video_count) OVER (), 0) AS supply_share,
          total_views / NULLIF(SUM(total_views) OVER (), 0) AS view_share
FROM x;
```

### 32

```sql
WITH x AS (
  SELECT v.category_id, SUM(f.daily_views) views,
         SUM(f.daily_likes + f.daily_coins + f.daily_favorites + f.daily_comments
             + f.daily_danmaku + f.daily_shares) interactions
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id
)
SELECT *, interactions / NULLIF(views, 0) AS category_rate,
          SUM(interactions) OVER () / NULLIF(SUM(views) OVER (), 0) AS platform_rate
FROM x;
```

### 33

```sql
SELECT creator_id, COUNT(*) /
  NULLIF(TIMESTAMPDIFF(MONTH, MIN(publish_time), MAX(publish_time)) + 1, 0)
  AS monthly_posting_frequency
FROM dim_video GROUP BY creator_id;
```

### 34

```sql
WITH x AS (
  SELECT v.creator_id, v.category_id, v.video_id, SUM(f.daily_views) views
  FROM dim_video v INNER JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.creator_id, v.category_id, v.video_id
), scored AS (
  SELECT *, PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY views) pr FROM x
)
SELECT creator_id, SUM(pr >= 0.90) / NULLIF(COUNT(*), 0) AS breakout_rate
FROM scored GROUP BY creator_id;
```

### 35

```sql
WITH x AS (
  SELECT f.creator_id,
    MIN(CASE WHEN follower_count >= 10000 THEN d.full_date END) first_10k,
    MIN(d.full_date) observation_start
  FROM fact_creator_daily f INNER JOIN dim_date d ON f.date_key = d.date_key
  GROUP BY f.creator_id
)
SELECT c.creator_id, x.first_10k,
       DATEDIFF(x.first_10k, GREATEST(c.created_at, x.observation_start)) days_to_10k
FROM dim_creator c LEFT JOIN x ON c.creator_id = x.creator_id;
```

### 36

```sql
WITH x AS (
  SELECT creator_id, DATE_FORMAT(MIN(publish_time), '%Y-%m-01') cohort_month
  FROM dim_video GROUP BY creator_id
)
SELECT cohort_month, COUNT(*) creator_count FROM x GROUP BY cohort_month;
```

### 37

```sql
WITH first_post AS (
  SELECT creator_id, DATE(MIN(publish_time) - INTERVAL (DAYOFMONTH(MIN(publish_time))-1) DAY) cohort_month
  FROM dim_video GROUP BY creator_id
), monthly AS (
  SELECT f.creator_id, d.month_start activity_month, MAX(f.follower_count) month_end_followers
  FROM fact_creator_daily f JOIN dim_date d ON f.date_key = d.date_key
  GROUP BY f.creator_id, d.month_start
)
SELECT p.cohort_month, TIMESTAMPDIFF(MONTH, p.cohort_month, m.activity_month) month_age,
       AVG(m.month_end_followers) average_followers
FROM first_post p JOIN monthly m ON p.creator_id = m.creator_id
WHERE m.activity_month >= p.cohort_month
GROUP BY p.cohort_month, month_age;
```

### 38

```sql
WITH x AS (
  SELECT v.category_id, v.creator_id, SUM(f.daily_views) views
  FROM dim_video v JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id, v.creator_id
), shares AS (
  SELECT *, views / NULLIF(SUM(views) OVER (PARTITION BY category_id), 0) share
  FROM x
)
SELECT category_id, SUM(POW(share, 2)) hhi FROM shares GROUP BY category_id;
```

### 39

```sql
WITH x AS (
  SELECT v.creator_id, SUM(f.daily_views) views
  FROM dim_video v JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.creator_id
), ranked AS (
  SELECT *, ROW_NUMBER() OVER (ORDER BY views DESC) rn, COUNT(*) OVER () n,
            SUM(views) OVER () platform_views FROM x
)
SELECT SUM(CASE WHEN rn <= CEIL(n * 0.05) THEN views ELSE 0 END)
       / NULLIF(MAX(platform_views), 0) AS top_5_rate
FROM ranked;
```

### 40

```sql
WITH x AS (
  SELECT v.video_id, v.category_id, SUM(f.daily_views) views,
    SUM(f.daily_likes + f.daily_coins + f.daily_favorites + f.daily_comments
        + f.daily_danmaku + f.daily_shares) / NULLIF(SUM(f.daily_views), 0) ir
  FROM dim_video v JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.video_id, v.category_id
), scored AS (
  SELECT *, PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY views) vp,
            PERCENT_RANK() OVER (PARTITION BY category_id ORDER BY ir) ip FROM x
)
SELECT *, CASE WHEN vp >= .5 AND ip >= .5 THEN '高播放-高互动'
               WHEN vp >= .5 THEN '高播放-低互动'
               WHEN ip >= .5 THEN '低播放-高互动'
               ELSE '低播放-低互动' END quadrant
FROM scored;
```

## 面试风格题（41—50）

### 41

```sql
WITH ranked AS (
  SELECT s.*, ROW_NUMBER() OVER (
    PARTITION BY video_id, stat_date ORDER BY source_row_id DESC
  ) rn
  FROM stg_video_daily s
)
SELECT * FROM ranked WHERE rn = 1;
```

`DISTINCT` 只能删除所有列完全相同的行；同一业务键可能有不同指标或导入时间，必须先定义“最后一行”的确定性规则。

### 42

```sql
WITH clean_daily AS (
  SELECT video_id, stat_date, GREATEST(COALESCE(daily_views, 0), 0) daily_views
  FROM stg_video_daily WHERE video_id IS NOT NULL AND stat_date IS NOT NULL
)
SELECT video_id, stat_date, daily_views,
       SUM(daily_views) OVER (PARTITION BY video_id ORDER BY stat_date
         ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) rebuilt_cumulative_views
FROM clean_daily;
```

正式清洗还应先按联合键去重，否则重复日会被重复累计。

### 43

```sql
WITH x AS (
  SELECT f.*, LAG(daily_views, 1) OVER (PARTITION BY video_id ORDER BY date_key) d1,
              LAG(daily_views, 2) OVER (PARTITION BY video_id ORDER BY date_key) d2,
              LAG(date_key, 2) OVER (PARTITION BY video_id ORDER BY date_key) start_date_key
  FROM fact_video_daily f
)
SELECT video_id, start_date_key, date_key AS end_date_key
FROM x WHERE d2 > d1 AND d1 > daily_views;
```

### 44

```sql
WITH eligible AS (
  SELECT v.category_id, v.video_id,
         MAX(CASE WHEN f.days_since_publish = 7 THEN f.cumulative_views END) d7_views
  FROM dim_video v JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id, v.video_id
  HAVING MAX(f.days_since_publish) >= 7
)
SELECT category_id, AVG(d7_views) average_d7_views
FROM eligible GROUP BY category_id ORDER BY average_d7_views DESC;
```

`HAVING MAX(days_since_publish) >= 7` 排除观察期不足 7 天的新视频，避免右删失偏差。

### 45

```sql
WITH p AS (SELECT * FROM vw_creator_performance), scored AS (
  SELECT p.*, PERCENT_RANK() OVER (ORDER BY monthly_posting_frequency) frequency_pr,
         AVG(follower_growth_rate) OVER () platform_growth_rate
  FROM p
)
SELECT * FROM scored
WHERE frequency_pr >= 0.5 AND follower_growth_rate > platform_growth_rate;
```

用 `PERCENT_RANK>=0.5` 表达中位倾向；存在大量并列时可用 `CUME_DIST` 或先计算两中间位置均值。

### 46

```sql
WITH x AS (
  SELECT v.category_id, v.creator_id, SUM(f.daily_views) views
  FROM dim_video v JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id, v.creator_id
), s AS (
  SELECT *, views / NULLIF(SUM(views) OVER (PARTITION BY category_id), 0) share,
         ROW_NUMBER() OVER (PARTITION BY category_id ORDER BY views DESC) rn
  FROM x
)
SELECT category_id,
       SUM(CASE WHEN rn <= 3 THEN share ELSE 0 END) top3_share,
       SUM(POW(share, 2)) hhi
FROM s GROUP BY category_id;
```

### 47

```sql
WITH category_followers AS (
  SELECT primary_category_id category_id, AVG(initial_followers) avg_followers
  FROM dim_creator GROUP BY primary_category_id
)
SELECT m.*, c.initial_followers, a.avg_followers
FROM vw_content_matrix m
JOIN dim_creator c ON m.creator_id = c.creator_id
JOIN category_followers a ON m.category_id = a.category_id
WHERE m.content_quadrant = '低播放-高互动'
  AND c.initial_followers < a.avg_followers;
```

### 48

```sql
WITH cohort AS (
  SELECT creator_id, DATE_FORMAT(MIN(publish_time), '%Y-%m-01') cohort_month
  FROM dim_video GROUP BY creator_id
), active AS (
  SELECT DISTINCT f.creator_id, d.month_start activity_month
  FROM fact_creator_daily f JOIN dim_date d ON f.date_key = d.date_key
  WHERE f.daily_video_count > 0
), aged AS (
  SELECT c.cohort_month, c.creator_id,
         TIMESTAMPDIFF(MONTH, c.cohort_month, a.activity_month) age_month
  FROM cohort c JOIN active a ON c.creator_id = a.creator_id
)
SELECT cohort_month,
  COUNT(DISTINCT CASE WHEN age_month = 1 THEN creator_id END)
  / NULLIF(COUNT(DISTINCT CASE WHEN age_month = 0 THEN creator_id END), 0) retention_m1
FROM aged GROUP BY cohort_month;
```

### 49

```sql
WITH x AS (
  SELECT f.*, LAG(follower_count) OVER
    (PARTITION BY creator_id ORDER BY date_key) previous_followers
  FROM fact_creator_daily f
)
SELECT * FROM x
WHERE previous_followers IS NOT NULL
  AND daily_follower_growth <> follower_count - previous_followers;
```

### 50

```sql
WITH category_base AS (
  SELECT v.category_id, COUNT(DISTINCT v.video_id) videos, SUM(f.daily_views) views,
         SUM(f.daily_likes + f.daily_coins + f.daily_favorites + f.daily_comments
             + f.daily_danmaku + f.daily_shares) interactions
  FROM dim_video v JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id
), shares AS (
  SELECT *, videos / NULLIF(SUM(videos) OVER (), 0) supply_share,
            views / NULLIF(SUM(views) OVER (), 0) view_share,
            interactions / NULLIF(SUM(interactions) OVER (), 0) interaction_share
  FROM category_base
), cv AS (
  SELECT v.category_id, v.creator_id, SUM(f.daily_views) views
  FROM dim_video v JOIN fact_video_daily f ON v.video_id = f.video_id
  GROUP BY v.category_id, v.creator_id
), creator_share AS (
  SELECT *, views / NULLIF(SUM(views) OVER (PARTITION BY category_id), 0) share FROM cv
), hhi AS (
  SELECT category_id, SUM(POW(share, 2)) hhi FROM creator_share GROUP BY category_id
)
SELECT s.*, (0.7 * view_share + 0.3 * interaction_share) / NULLIF(supply_share, 0) opportunity_index,
       h.hhi,
       CASE WHEN view_share - supply_share > .02 THEN '供给不足'
            WHEN view_share - supply_share < -.02 THEN '供给偏多'
            ELSE '相对平衡' END supply_feedback_status
FROM shares s JOIN hhi h ON s.category_id = h.category_id;
```

