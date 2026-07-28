"""在本地 CSV 或 MySQL 正式层上运行数据质量检查。"""

from __future__ import annotations

import argparse
import logging
from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from src.database import DEFAULT_CONFIG_PATH, PROJECT_ROOT, create_mysql_engine, load_config

LOGGER = logging.getLogger(__name__)


def _result(check_name: str, failed_rows: int, description: str) -> dict[str, Any]:
    """构建统一的检查结果。"""
    return {
        "check_name": check_name,
        "status": "PASS" if failed_rows == 0 else "FAIL",
        "failed_rows": int(failed_rows),
        "description": description,
    }


def check_processed_data(processed_dir: Path) -> pd.DataFrame:
    """检查生成器产出的清洁基准 CSV。"""
    creators = pd.read_csv(processed_dir / "dim_creator.csv", encoding="utf-8-sig")
    categories = pd.read_csv(processed_dir / "dim_category.csv", encoding="utf-8-sig")
    videos = pd.read_csv(processed_dir / "dim_video.csv", encoding="utf-8-sig")
    video_daily = pd.read_csv(processed_dir / "fact_video_daily.csv", encoding="utf-8-sig")
    creator_daily = pd.read_csv(processed_dir / "fact_creator_daily.csv", encoding="utf-8-sig")
    results = [
        _result("creator_primary_key", creators["creator_id"].duplicated().sum(), "创作者主键不重复"),
        _result("video_primary_key", videos["video_id"].duplicated().sum(), "视频主键不重复"),
        _result(
            "video_daily_primary_key",
            video_daily.duplicated(["video_id", "stat_date"]).sum(),
            "视频日事实联合主键不重复",
        ),
        _result(
            "creator_daily_primary_key",
            creator_daily.duplicated(["creator_id", "stat_date"]).sum(),
            "创作者日事实联合主键不重复",
        ),
        _result(
            "video_creator_foreign_key",
            (~videos["creator_id"].isin(creators["creator_id"])).sum(),
            "视频创作者外键可匹配",
        ),
        _result(
            "video_category_foreign_key",
            (~videos["category_id"].isin(categories["category_id"])).sum(),
            "视频分区外键可匹配",
        ),
        _result(
            "fact_video_foreign_key",
            (~video_daily["video_id"].isin(videos["video_id"])).sum(),
            "视频事实外键可匹配",
        ),
    ]
    metric_columns = [column for column in video_daily if column.startswith(("daily_", "cumulative_"))]
    negative_count = int((video_daily[metric_columns] < 0).to_numpy().sum())
    results.append(_result("non_negative_video_metrics", negative_count, "播放和互动指标非负"))
    ordered = video_daily.sort_values(["video_id", "stat_date"])
    decrease_count = int((ordered.groupby("video_id")["cumulative_views"].diff() < 0).sum())
    results.append(_result("cumulative_views_monotonic", decrease_count, "累计播放量单调不下降"))
    interaction_columns = [
        "daily_likes",
        "daily_coins",
        "daily_favorites",
        "daily_comments",
        "daily_danmaku",
        "daily_shares",
    ]
    unreasonable = int(
        np.logical_or.reduce(
            [(video_daily[column] > video_daily["daily_views"]).to_numpy() for column in interaction_columns]
        ).sum()
    )
    results.append(_result("interaction_reasonable", unreasonable, "单项互动不超过当日播放量"))
    results.append(
        _result(
            "creator_followers_non_negative",
            int((creator_daily[["follower_count", "daily_follower_growth"]] < 0).to_numpy().sum()),
            "粉丝指标非负",
        )
    )
    return pd.DataFrame(results)


def check_mysql(config_path: Path | str) -> pd.DataFrame:
    """读取 MySQL 中由 05 号 SQL 创建的质量报告视图。"""
    engine = create_mysql_engine(config_path)
    try:
        with engine.connect() as connection:
            return pd.read_sql(text("SELECT * FROM vw_data_quality_report"), connection)
    finally:
        engine.dispose()


def parse_args() -> argparse.Namespace:
    """解析命令行参数。"""
    parser = argparse.ArgumentParser(description="运行数据质量检查")
    parser.add_argument("--source", choices=["csv", "mysql"], default="csv")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG_PATH)
    parser.add_argument("--fail-on-error", action="store_true")
    return parser.parse_args()


def main() -> None:
    """命令行入口。"""
    logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")
    args = parse_args()
    try:
        config = load_config(args.config)
        if args.source == "mysql":
            report = check_mysql(args.config)
        else:
            report = check_processed_data(PROJECT_ROOT / config["paths"]["processed"])
        output_path = PROJECT_ROOT / config["paths"]["outputs"] / "data_quality_report.csv"
        output_path.parent.mkdir(parents=True, exist_ok=True)
        report.to_csv(output_path, index=False, encoding="utf-8-sig")
        print(report.to_string(index=False))
        if args.fail_on_error and (report["status"] != "PASS").any():
            raise SystemExit(2)
    except (OSError, ValueError, KeyError, SQLAlchemyError) as exc:
        LOGGER.exception("质量检查失败：%s", exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    main()

