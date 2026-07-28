# 数据字典

所有表使用 `utf8mb4`。正式模型采用维度表 + 日度事实表；staging 表字段与对应业务表基本一致，额外包含自增 `source_row_id` 和 `ingested_at`，且允许空值与重复。

## dim_date

| 字段 | 类型 | 含义 |
|---|---|---|
| date_key | INT, PK | `YYYYMMDD` 日期代理键 |
| full_date | DATE, UK | 自然日期 |
| year / quarter / month | SMALLINT/TINYINT | 年、季度、月 |
| month_start | DATE | 所在月份第一天，同期群连接字段 |
| week_of_year | TINYINT | ISO 周序号 |
| day_of_month | TINYINT | 月内日 |
| day_of_week | TINYINT | 周一=1，周日=7 |
| is_weekend | TINYINT | 是否周末 |

## dim_category

| 字段 | 类型 | 含义 |
|---|---|---|
| category_id | BIGINT, PK | 分区编号 |
| category_name | VARCHAR(100) | 分区名称 |
| parent_category | VARCHAR(100) | 上级主题组 |
| view_multiplier | DECIMAL | 生成器中的分区播放系数 |
| interaction_multiplier | DECIMAL | 生成器中的分区互动系数 |

后两个系数只描述模拟机制，分析真实数据时可保留为 1 或改为外部业务属性。

## dim_creator

| 字段 | 类型 | 含义 |
|---|---|---|
| creator_id | VARCHAR(32), PK | 创作者业务编号 |
| creator_name | VARCHAR(255) | 创作者名称，缺失时填匿名名称 |
| created_at | DATE | 账号创建日期 |
| primary_category_id | BIGINT, FK | 主创作分区 |
| initial_followers | BIGINT UNSIGNED | 观察窗口开始前粉丝基础 |
| creator_level | TINYINT | 模拟等级，0—6 |
| is_verified | TINYINT | 认证标记，0/1 |

## dim_video

| 字段 | 类型 | 含义 |
|---|---|---|
| video_id | VARCHAR(32), PK | 视频业务编号 |
| creator_id | VARCHAR(32), FK | 投稿创作者 |
| category_id | BIGINT, FK | 视频所属分区 |
| title | VARCHAR(500) | 视频标题 |
| publish_time | DATETIME | 发布时间 |
| duration_seconds | INT UNSIGNED | 时长（秒），正式层限制 1—86400 |
| content_quality_score | DECIMAL(6,4) | 模拟内容质量潜变量，0—1 |
| is_breakout | TINYINT | 生成阶段随机爆款潜变量，不等于分析口径爆款 |

## fact_video_daily

粒度：一条视频在一个自然日一行；联合主键 `(video_id, date_key)`。

| 字段 | 类型 | 含义 |
|---|---|---|
| video_id | VARCHAR(32), PK/FK | 视频编号 |
| date_key | INT, PK/FK | 统计日期键 |
| days_since_publish | SMALLINT UNSIGNED | 发布后第几天，发布日为 0 |
| daily_views | BIGINT UNSIGNED | 当日新增播放 |
| daily_likes | BIGINT UNSIGNED | 当日点赞 |
| daily_coins | BIGINT UNSIGNED | 当日投币 |
| daily_favorites | BIGINT UNSIGNED | 当日收藏 |
| daily_comments | BIGINT UNSIGNED | 当日评论 |
| daily_danmaku | BIGINT UNSIGNED | 当日弹幕 |
| daily_shares | BIGINT UNSIGNED | 当日分享 |
| cumulative_views | BIGINT UNSIGNED | 截至当日累计播放 |
| cumulative_likes 等六列 | BIGINT UNSIGNED | 截至当日累计互动 |

04 号 SQL 忽略 staging 中不可信的累计值，按清洁后的日增量重新累计。每个单项日互动量被限制为不超过当日播放量。

## fact_creator_daily

粒度：一名创作者在一个自然日一行；联合主键 `(creator_id, date_key)`。

| 字段 | 类型 | 含义 |
|---|---|---|
| creator_id | VARCHAR(32), PK/FK | 创作者编号 |
| date_key | INT, PK/FK | 统计日期键 |
| follower_count | BIGINT UNSIGNED | 当日末粉丝快照 |
| daily_follower_growth | BIGINT UNSIGNED | 对单调修正后的快照使用 LAG 计算 |
| daily_video_count | INT UNSIGNED | 当日投稿数 |

## staging CSV 契约

| CSV | 对应表 | 必要业务键 |
|---|---|---|
| stg_category.csv | stg_category | category_id |
| stg_creator.csv | stg_creator | creator_id |
| stg_video.csv | stg_video | video_id、creator_id |
| stg_video_daily.csv | stg_video_daily | video_id、stat_date |
| stg_creator_daily.csv | stg_creator_daily | creator_id、stat_date |

CSV 日期使用 `YYYY-MM-DD`，时间使用 pandas 可解析的 ISO 风格。空字符串会由导入程序转换为 SQL `NULL`。

