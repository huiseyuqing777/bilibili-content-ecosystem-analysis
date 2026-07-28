-- 03：建立外键和面向日期、分区、创作者、发布时间的常用查询索引。
USE bilibili_analysis;

ALTER TABLE dim_creator
    ADD CONSTRAINT fk_creator_primary_category
    FOREIGN KEY (primary_category_id) REFERENCES dim_category(category_id);

ALTER TABLE dim_video
    ADD CONSTRAINT fk_video_creator
        FOREIGN KEY (creator_id) REFERENCES dim_creator(creator_id),
    ADD CONSTRAINT fk_video_category
        FOREIGN KEY (category_id) REFERENCES dim_category(category_id);

ALTER TABLE fact_video_daily
    ADD CONSTRAINT fk_video_daily_video
        FOREIGN KEY (video_id) REFERENCES dim_video(video_id),
    ADD CONSTRAINT fk_video_daily_date
        FOREIGN KEY (date_key) REFERENCES dim_date(date_key);

ALTER TABLE fact_creator_daily
    ADD CONSTRAINT fk_creator_daily_creator
        FOREIGN KEY (creator_id) REFERENCES dim_creator(creator_id),
    ADD CONSTRAINT fk_creator_daily_date
        FOREIGN KEY (date_key) REFERENCES dim_date(date_key);

CREATE INDEX idx_creator_primary_category ON dim_creator(primary_category_id);
CREATE INDEX idx_video_creator_publish ON dim_video(creator_id, publish_time);
CREATE INDEX idx_video_category_publish ON dim_video(category_id, publish_time);
CREATE INDEX idx_video_publish_time ON dim_video(publish_time);
CREATE INDEX idx_video_daily_date_video ON fact_video_daily(date_key, video_id);
CREATE INDEX idx_video_daily_age ON fact_video_daily(days_since_publish, video_id);
CREATE INDEX idx_creator_daily_date_creator ON fact_creator_daily(date_key, creator_id);

