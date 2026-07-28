"""生成可复现、具有业务特征的 B站模拟数据。"""

from __future__ import annotations

import argparse
import logging
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd
from faker import Faker

from src.database import DEFAULT_CONFIG_PATH, PROJECT_ROOT, load_config

LOGGER = logging.getLogger(__name__)
STAGING_FILE_MAP = {
    "categories": "stg_category.csv",
    "creators": "stg_creator.csv",
    "videos": "stg_video.csv",
    "video_daily": "stg_video_daily.csv",
    "creator_daily": "stg_creator_daily.csv",
}
PROCESSED_FILE_MAP = {
    "dates": "dim_date.csv",
    "categories": "dim_category.csv",
    "creators": "dim_creator.csv",
    "videos": "dim_video.csv",
    "video_daily": "fact_video_daily.csv",
    "creator_daily": "fact_creator_daily.csv",
}


@dataclass(frozen=True)
class GeneratedDataset:
    """保存一组相互关联的清洁数据表。"""

    dates: pd.DataFrame
    categories: pd.DataFrame
    creators: pd.DataFrame
    videos: pd.DataFrame
    video_daily: pd.DataFrame
    creator_daily: pd.DataFrame

    def as_dict(self) -> dict[str, pd.DataFrame]:
        """按表名返回数据框字典。"""
        return {
            "dates": self.dates,
            "categories": self.categories,
            "creators": self.creators,
            "videos": self.videos,
            "video_daily": self.video_daily,
            "creator_daily": self.creator_daily,
        }


def _resolve_scale(
    config: dict[str, Any], scale: str, overrides: dict[str, int] | None
) -> dict[str, int]:
    """校验规模配置，并允许测试用例传入小规模覆盖值。"""
    if scale not in config["scales"]:
        raise ValueError(f"未知规模 {scale!r}，可选值：{list(config['scales'])}")
    result = {key: int(value) for key, value in config["scales"][scale].items()}
    if overrides:
        result.update({key: int(value) for key, value in overrides.items()})
    if min(result["creators"], result["videos"], result["days"]) <= 0:
        raise ValueError("creators、videos、days 必须为正整数")
    if result["videos"] < result["creators"]:
        raise ValueError("videos 不能少于 creators，否则无法保证每位创作者有投稿")
    return result


def _build_date_dimension(start_date: pd.Timestamp, days: int) -> pd.DataFrame:
    """构建标准日期维表。"""
    dates = pd.date_range(start_date, periods=days, freq="D")
    iso = dates.isocalendar()
    return pd.DataFrame(
        {
            "date_key": dates.strftime("%Y%m%d").astype(int),
            "full_date": dates.date,
            "year": dates.year,
            "quarter": dates.quarter,
            "month": dates.month,
            "month_start": dates.to_period("M").to_timestamp().date,
            "week_of_year": iso.week.to_numpy(dtype=int),
            "day_of_month": dates.day,
            "day_of_week": dates.dayofweek + 1,
            "is_weekend": (dates.dayofweek >= 5).astype(int),
        }
    )


def _build_categories(config: dict[str, Any]) -> pd.DataFrame:
    """从配置创建分区维表。"""
    return pd.DataFrame(config["categories"])[
        [
            "category_id",
            "category_name",
            "parent_category",
            "view_multiplier",
            "interaction_multiplier",
        ]
    ]


def _build_creators(
    rng: np.random.Generator,
    faker: Faker,
    count: int,
    start_date: pd.Timestamp,
    category_ids: np.ndarray,
) -> pd.DataFrame:
    """生成具有粉丝长尾特征的创作者。"""
    creator_ids = [f"UP{i:07d}" for i in range(1, count + 1)]
    created_offsets = rng.integers(30, 900, size=count)
    initial_followers = np.maximum(
        10, np.rint(rng.lognormal(mean=7.2, sigma=1.55, size=count))
    ).astype(np.int64)
    initial_followers = np.minimum(initial_followers, 8_000_000)
    levels = np.select(
        [initial_followers >= 1_000_000, initial_followers >= 100_000, initial_followers >= 10_000],
        [6, 5, 4],
        default=3,
    )
    return pd.DataFrame(
        {
            "creator_id": creator_ids,
            "creator_name": [faker.user_name() for _ in range(count)],
            "created_at": (start_date - pd.to_timedelta(created_offsets, unit="D")).date,
            "primary_category_id": rng.choice(category_ids, size=count),
            "initial_followers": initial_followers,
            "creator_level": levels.astype(int),
            "is_verified": (rng.random(count) < np.minimum(0.65, initial_followers / 500_000)).astype(int),
        }
    )


def _build_videos(
    rng: np.random.Generator,
    faker: Faker,
    creators: pd.DataFrame,
    categories: pd.DataFrame,
    video_count: int,
    start_date: pd.Timestamp,
    days: int,
    generation_config: dict[str, Any],
) -> pd.DataFrame:
    """生成投稿；活跃度和投稿数同样呈长尾分布。"""
    creator_count = len(creators)
    activity_weights = rng.pareto(1.8, creator_count) + 0.15
    activity_weights /= activity_weights.sum()
    guaranteed = creators["creator_id"].to_numpy()
    remaining = rng.choice(
        guaranteed, size=video_count - creator_count, replace=True, p=activity_weights
    )
    creator_ids = np.concatenate([guaranteed, remaining])
    rng.shuffle(creator_ids)

    creator_lookup = creators.set_index("creator_id")
    primary_categories = creator_lookup.loc[creator_ids, "primary_category_id"].to_numpy()
    category_ids = categories["category_id"].to_numpy()
    explore_categories = rng.choice(category_ids, size=video_count)
    loyal = rng.random(video_count) < float(generation_config["creator_category_loyalty"])
    chosen_categories = np.where(loyal, primary_categories, explore_categories)
    min_offset = -int(generation_config["pre_observation_publish_days"])
    publish_offsets = rng.integers(min_offset, days, size=video_count)
    publish_hours = rng.integers(0, 24, size=video_count)
    publish_minutes = rng.integers(0, 60, size=video_count)
    publish_times = (
        start_date
        + pd.to_timedelta(publish_offsets, unit="D")
        + pd.to_timedelta(publish_hours, unit="h")
        + pd.to_timedelta(publish_minutes, unit="m")
    )
    quality = np.clip(rng.beta(2.4, 2.0, size=video_count), 0.05, 0.99)
    is_breakout = rng.random(video_count) < float(generation_config["breakout_probability"])
    return pd.DataFrame(
        {
            "video_id": [f"BV{i:010d}" for i in range(1, video_count + 1)],
            "creator_id": creator_ids,
            "category_id": chosen_categories.astype(int),
            "title": [faker.sentence(nb_words=6).rstrip("。").rstrip(".") for _ in range(video_count)],
            "publish_time": publish_times,
            "duration_seconds": np.clip(rng.lognormal(5.4, 0.85, video_count), 15, 7200).astype(int),
            "content_quality_score": np.round(quality, 4),
            "is_breakout": is_breakout.astype(int),
        }
    )


def _build_video_daily(
    rng: np.random.Generator,
    videos: pd.DataFrame,
    creators: pd.DataFrame,
    categories: pd.DataFrame,
    start_date: pd.Timestamp,
    days: int,
) -> pd.DataFrame:
    """生成按发布天数衰减的视频日度播放与互动。"""
    end_date = start_date + pd.to_timedelta(int(days) - 1, unit="D")
    creator_followers = creators.set_index("creator_id")["initial_followers"]
    category_view = categories.set_index("category_id")["view_multiplier"]
    category_interaction = categories.set_index("category_id")["interaction_multiplier"]
    frames: list[pd.DataFrame] = []

    for row in videos.itertuples(index=False):
        publish_date = pd.Timestamp(row.publish_time).normalize()
        first_date = max(start_date, publish_date)
        if first_date > end_date:
            continue
        dates = pd.date_range(first_date, end_date, freq="D")
        ages = (dates - publish_date).days.to_numpy(dtype=int)
        followers = int(creator_followers.loc[row.creator_id])
        view_multiplier = float(category_view.loc[row.category_id])
        interaction_multiplier = float(category_interaction.loc[row.category_id])
        quality = float(row.content_quality_score)
        breakout_factor = float(rng.uniform(8.0, 35.0)) if row.is_breakout else 1.0
        creator_effect = np.power(followers + 80, 0.66)
        launch_strength = creator_effect * (0.50 + 2.4 * quality) * view_multiplier
        launch_strength *= breakout_factor * float(rng.lognormal(0.0, 0.45))
        decay_speed = float(rng.uniform(0.10, 0.26)) / (0.75 + quality)
        expected_views = launch_strength * np.exp(-decay_speed * ages) + np.maximum(1.0, launch_strength * 0.012)
        weekend_boost = np.where(dates.dayofweek >= 5, 1.10, 1.0)
        daily_views = rng.poisson(np.maximum(0.5, expected_views * weekend_boost)).astype(np.int64)

        # 各互动指标基于播放量生成，概率受内容质量和分区共同影响。
        like_rate = np.clip((0.025 + quality * 0.075) * interaction_multiplier, 0.01, 0.22)
        coin_rate = np.clip((0.006 + quality * 0.030) * interaction_multiplier, 0.002, 0.10)
        favorite_rate = np.clip((0.008 + quality * 0.032) * interaction_multiplier, 0.002, 0.12)
        comment_rate = np.clip((0.002 + quality * 0.010) * interaction_multiplier, 0.001, 0.06)
        danmaku_rate = np.clip((0.003 + quality * 0.015) * interaction_multiplier, 0.001, 0.08)
        share_rate = np.clip((0.001 + quality * 0.006) * interaction_multiplier, 0.0005, 0.04)
        daily_likes = rng.binomial(daily_views, like_rate)
        daily_coins = rng.binomial(daily_views, coin_rate)
        daily_favorites = rng.binomial(daily_views, favorite_rate)
        daily_comments = rng.binomial(daily_views, comment_rate)
        daily_danmaku = rng.binomial(daily_views, danmaku_rate)
        daily_shares = rng.binomial(daily_views, share_rate)
        frames.append(
            pd.DataFrame(
                {
                    "video_id": row.video_id,
                    "stat_date": dates.date,
                    "days_since_publish": ages,
                    "daily_views": daily_views,
                    "daily_likes": daily_likes,
                    "daily_coins": daily_coins,
                    "daily_favorites": daily_favorites,
                    "daily_comments": daily_comments,
                    "daily_danmaku": daily_danmaku,
                    "daily_shares": daily_shares,
                    "cumulative_views": np.cumsum(daily_views),
                    "cumulative_likes": np.cumsum(daily_likes),
                    "cumulative_coins": np.cumsum(daily_coins),
                    "cumulative_favorites": np.cumsum(daily_favorites),
                    "cumulative_comments": np.cumsum(daily_comments),
                    "cumulative_danmaku": np.cumsum(daily_danmaku),
                    "cumulative_shares": np.cumsum(daily_shares),
                }
            )
        )
    if not frames:
        raise ValueError("没有生成任何视频日度记录，请检查日期配置")
    return pd.concat(frames, ignore_index=True)


def _build_creator_daily(
    rng: np.random.Generator,
    creators: pd.DataFrame,
    videos: pd.DataFrame,
    video_daily: pd.DataFrame,
    start_date: pd.Timestamp,
    days: int,
) -> pd.DataFrame:
    """根据曝光转粉和自然增长生成创作者粉丝快照。"""
    enriched_views = video_daily.merge(
        videos[["video_id", "creator_id"]], on="video_id", how="inner", validate="many_to_one"
    )
    views_by_creator_date = (
        enriched_views.groupby(["creator_id", "stat_date"], as_index=False)["daily_views"].sum()
    )
    view_lookup = views_by_creator_date.set_index(["creator_id", "stat_date"])["daily_views"]
    dates = pd.date_range(start_date, periods=days, freq="D")
    records: list[dict[str, Any]] = []
    publish_counts = videos.assign(publish_date=pd.to_datetime(videos["publish_time"]).dt.date)
    publish_lookup = publish_counts.groupby(["creator_id", "publish_date"]).size()

    for creator in creators.itertuples(index=False):
        followers = int(creator.initial_followers)
        organic_rate = max(0.2, np.log1p(followers) * 0.09)
        for date in dates:
            date_value = date.date()
            daily_views = int(view_lookup.get((creator.creator_id, date_value), 0))
            conversion_rate = float(rng.uniform(0.00025, 0.0012))
            daily_growth = int(rng.poisson(organic_rate + daily_views * conversion_rate))
            followers += daily_growth
            records.append(
                {
                    "creator_id": creator.creator_id,
                    "stat_date": date_value,
                    "follower_count": followers,
                    "daily_follower_growth": daily_growth,
                    "daily_video_count": int(publish_lookup.get((creator.creator_id, date_value), 0)),
                }
            )
    return pd.DataFrame.from_records(records)


def generate_dataset(
    scale: str = "small",
    config_path: Path | str = DEFAULT_CONFIG_PATH,
    *,
    overrides: dict[str, int] | None = None,
) -> GeneratedDataset:
    """按指定规模生成一组清洁、确定性的关联数据。"""
    config = load_config(config_path)
    scale_config = _resolve_scale(config, scale, overrides)
    seed = int(config["project"]["random_seed"])
    rng = np.random.default_rng(seed)
    Faker.seed(seed)
    faker = Faker("zh_CN")
    start_date = pd.Timestamp(config["project"]["observation_start"])
    categories = _build_categories(config)
    creators = _build_creators(
        rng,
        faker,
        scale_config["creators"],
        start_date,
        categories["category_id"].to_numpy(),
    )
    videos = _build_videos(
        rng,
        faker,
        creators,
        categories,
        scale_config["videos"],
        start_date,
        scale_config["days"],
        config["generation"],
    )
    video_daily = _build_video_daily(
        rng, videos, creators, categories, start_date, scale_config["days"]
    )
    creator_daily = _build_creator_daily(
        rng, creators, videos, video_daily, start_date, scale_config["days"]
    )
    dates = _build_date_dimension(start_date, scale_config["days"])
    LOGGER.info(
        "生成 %s 数据：创作者 %d、视频 %d、视频日记录 %d",
        scale,
        len(creators),
        len(videos),
        len(video_daily),
    )
    return GeneratedDataset(dates, categories, creators, videos, video_daily, creator_daily)


def inject_staging_anomalies(
    dataset: GeneratedDataset,
    config: dict[str, Any],
) -> dict[str, pd.DataFrame]:
    """复制清洁数据并注入可被 SQL 清洗识别的缺失、重复和异常值。"""
    rng = np.random.default_rng(int(config["project"]["random_seed"]) + 1000)
    tables = {name: frame.copy(deep=True) for name, frame in dataset.as_dict().items() if name != "dates"}
    anomaly_rate = float(config["generation"]["anomaly_rate"])
    max_duplicates = int(config["generation"]["max_duplicate_rows"])

    def add_duplicates(frame: pd.DataFrame) -> pd.DataFrame:
        duplicate_count = min(max_duplicates, max(1, int(len(frame) * anomaly_rate)))
        indexes = rng.choice(frame.index.to_numpy(), size=duplicate_count, replace=False)
        return pd.concat([frame, frame.loc[indexes].copy()], ignore_index=True)

    tables["creators"] = add_duplicates(tables["creators"])
    tables["videos"] = add_duplicates(tables["videos"])
    tables["video_daily"] = add_duplicates(tables["video_daily"])
    tables["creator_daily"] = add_duplicates(tables["creator_daily"])

    # 少量字段缺失：关键键缺失记录应在 SQL 清洗阶段被过滤，描述字段会被填充。
    tables["creators"].loc[0, "creator_name"] = None
    tables["videos"].loc[0, "title"] = None
    tables["videos"].loc[1, "category_id"] = np.nan
    tables["video_daily"].loc[0, "video_id"] = None

    # 异常值：负数、互动超过播放、累计值回退；正式层会重算累计指标并限制范围。
    tables["video_daily"].loc[1, "daily_views"] = -100
    tables["video_daily"].loc[2, "daily_likes"] = int(
        tables["video_daily"].loc[2, "daily_views"]
    ) + 1000
    tables["video_daily"].loc[3, "cumulative_views"] = 0
    tables["creator_daily"].loc[0, "follower_count"] = -10
    tables["creator_daily"].loc[1, "daily_follower_growth"] = -50
    return tables


def write_dataset(
    dataset: GeneratedDataset,
    config: dict[str, Any],
    *,
    include_anomalies: bool = True,
) -> None:
    """写出 staging 原始 CSV 和清洁基准 CSV。"""
    raw_dir = PROJECT_ROOT / config["paths"]["raw"]
    processed_dir = PROJECT_ROOT / config["paths"]["processed"]
    raw_dir.mkdir(parents=True, exist_ok=True)
    processed_dir.mkdir(parents=True, exist_ok=True)
    staging = inject_staging_anomalies(dataset, config) if include_anomalies else {
        name: frame.copy() for name, frame in dataset.as_dict().items() if name != "dates"
    }
    for name, filename in STAGING_FILE_MAP.items():
        staging[name].to_csv(raw_dir / filename, index=False, encoding="utf-8-sig")
    for name, filename in PROCESSED_FILE_MAP.items():
        dataset.as_dict()[name].to_csv(processed_dir / filename, index=False, encoding="utf-8-sig")
    LOGGER.info("CSV 已写入 %s 和 %s", raw_dir, processed_dir)


def parse_args() -> argparse.Namespace:
    """解析命令行参数。"""
    parser = argparse.ArgumentParser(description="生成 B站内容生态模拟数据")
    parser.add_argument("--scale", choices=["small", "medium", "large"], default="small")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG_PATH)
    parser.add_argument("--clean-staging", action="store_true", help="不向 staging 注入异常")
    return parser.parse_args()


def main() -> None:
    """命令行入口。"""
    logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")
    args = parse_args()
    try:
        config = load_config(args.config)
        dataset = generate_dataset(args.scale, args.config)
        write_dataset(dataset, config, include_anomalies=not args.clean_staging)
    except (OSError, ValueError, KeyError) as exc:
        LOGGER.exception("数据生成失败：%s", exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    main()

