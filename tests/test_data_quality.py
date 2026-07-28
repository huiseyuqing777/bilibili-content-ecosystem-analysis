"""正式层模拟数据的关系与业务约束测试。"""

from __future__ import annotations

import numpy as np
import pytest

from src.generate_synthetic_data import generate_dataset


@pytest.fixture(scope="module")
def dataset():
    """生成一次 small 数据供质量测试共享。"""
    return generate_dataset("small")


def test_primary_keys_are_unique(dataset) -> None:
    """所有维表主键和事实表联合主键均不重复。"""
    assert not dataset.categories["category_id"].duplicated().any()
    assert not dataset.creators["creator_id"].duplicated().any()
    assert not dataset.videos["video_id"].duplicated().any()
    assert not dataset.video_daily.duplicated(["video_id", "stat_date"]).any()
    assert not dataset.creator_daily.duplicated(["creator_id", "stat_date"]).any()


def test_foreign_keys_match(dataset) -> None:
    """事实表和视频维表的外键都能命中父表。"""
    assert dataset.videos["creator_id"].isin(dataset.creators["creator_id"]).all()
    assert dataset.videos["category_id"].isin(dataset.categories["category_id"]).all()
    assert dataset.video_daily["video_id"].isin(dataset.videos["video_id"]).all()
    assert dataset.creator_daily["creator_id"].isin(dataset.creators["creator_id"]).all()


def test_metrics_are_non_negative(dataset) -> None:
    """播放、互动和粉丝指标非负。"""
    video_metrics = dataset.video_daily.filter(regex="^(daily|cumulative)_")
    assert (video_metrics >= 0).all().all()
    assert (dataset.creator_daily[["follower_count", "daily_follower_growth"]] >= 0).all().all()


def test_cumulative_views_never_decrease(dataset) -> None:
    """累计播放量按视频与日期排序后单调不下降。"""
    ordered = dataset.video_daily.sort_values(["video_id", "stat_date"])
    differences = ordered.groupby("video_id")["cumulative_views"].diff()
    assert not (differences.dropna() < 0).any()


def test_interactions_are_within_reasonable_range(dataset) -> None:
    """任一单项日互动量不得超过当日播放量。"""
    daily = dataset.video_daily
    interaction_columns = [
        "daily_likes",
        "daily_coins",
        "daily_favorites",
        "daily_comments",
        "daily_danmaku",
        "daily_shares",
    ]
    comparisons = np.column_stack(
        [(daily[column] <= daily["daily_views"]).to_numpy() for column in interaction_columns]
    )
    assert comparisons.all()

