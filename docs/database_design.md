# 数据库设计

## 模型选择

项目采用星型模型。`dim_video` 同时连接分区和创作者，两个日度事实表共享 `dim_date`，使内容表现与粉丝成长可以沿日期、分区、创作者和视频钻取。

```mermaid
erDiagram
    dim_category ||--o{ dim_creator : "主创分区"
    dim_category ||--o{ dim_video : "内容分区"
    dim_creator ||--o{ dim_video : "投稿"
    dim_video ||--o{ fact_video_daily : "每日表现"
    dim_creator ||--o{ fact_creator_daily : "每日粉丝"
    dim_date ||--o{ fact_video_daily : "统计日期"
    dim_date ||--o{ fact_creator_daily : "统计日期"
```

## 分层与数据流

```text
Python 固定种子模拟/未来真实 CSV
              ↓
stg_* 原始层（允许脏数据）
              ↓ 04_data_cleaning.sql
dim_* + fact_* 正式层（主外键、检查约束、单调累计）
              ↓ 06—12 探索分析 / 13 稳定视图
outputs/*.csv → Power BI
```

staging 与正式层分离有三个目的：保留源数据问题以便审计；让清洗逻辑可重复执行；避免数据源格式变化直接污染报表。

## 主键与外键

- 维表使用稳定业务编号作为主键；`dim_date.date_key` 使用整数日期键。
- `fact_video_daily` 联合主键为 `(video_id, date_key)`。
- `fact_creator_daily` 联合主键为 `(creator_id, date_key)`。
- 03 号 SQL 建立六条外键，保证视频、创作者、分区和日期关系完整。

## 索引策略

- `dim_video(creator_id, publish_time)`：投稿频率、首次投稿、创作者视频列表。
- `dim_video(category_id, publish_time)`：分区趋势和同期内容供给。
- `fact_video_daily(date_key, video_id)`：平台/分区日趋势。
- `fact_video_daily(days_since_publish, video_id)`：生命周期第 N 天分析。
- `fact_creator_daily(date_key, creator_id)`：日粉丝趋势。

联合主键天然提供以实体为首列的索引，额外索引补齐以日期为首列的查询方向。索引不覆盖每个指标列，避免大事实表写入成本过高。

## 清洗策略

1. 用 `ROW_NUMBER()` 按业务键保留最后导入行。
2. 关键键缺失行过滤；非关键名称用可追踪的默认值补齐。
3. 视频的无效分区回退到创作者主分区；无法匹配创作者的视频丢弃。
4. 负数指标归零，视频时长、质量分和布尔字段限制在合法区间。
5. 日互动以日播放为上限，避免明显不合理比率。
6. staging 累计值不直接进入正式层；对清洁日增量使用 `SUM OVER` 重建。
7. 粉丝快照用历史最大值修复回退，再用 `LAG` 计算增长。

## 可扩展性

真实业务可增加 `dim_tag`、`bridge_video_tag`、曝光/观看事实、用户分群以及 SCD2 创作者属性。大规模运行建议把 CSV 导入换成 `LOAD DATA LOCAL INFILE`，对事实表按月分区，并使用调度器实现增量水位管理。

