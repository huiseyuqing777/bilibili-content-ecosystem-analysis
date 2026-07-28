"""模拟数据生成器测试。"""

from __future__ import annotations

import hashlib

import pandas as pd
import pytest

from src.database import load_config
from src.generate_synthetic_data import generate_dataset


@pytest.fixture(scope="module")
def small_dataset():
    """模块级复用 small 数据，缩短测试时间。"""
    return generate_dataset("small")


def _frame_digest(frame: pd.DataFrame) -> str:
    """计算不依赖 CSV 格式的稳定数据摘要。"""
    hashed = pd.util.hash_pandas_object(frame, index=True).to_numpy().tobytes()
    return hashlib.sha256(hashed).hexdigest()


def test_small_scale_counts(small_dataset) -> None:
    """small 规模满足配置定义。"""
    assert len(small_dataset.creators) == 50
    assert len(small_dataset.videos) == 1000
    assert len(small_dataset.dates) == 30


def test_medium_scale_configuration_is_supported() -> None:
    """medium 规模参数完整，并可通过轻量覆盖走完整生成链路。"""
    config = load_config()
    assert config["scales"]["medium"] == {"creators": 500, "videos": 10000, "days": 60}
    smoke = generate_dataset(
        "medium", overrides={"creators": 12, "videos": 36, "days": 7}
    )
    assert (len(smoke.creators), len(smoke.videos), len(smoke.dates)) == (12, 36, 7)


def test_fixed_seed_is_reproducible() -> None:
    """固定种子 42 对所有核心实体产生一致结果。"""
    overrides = {"creators": 10, "videos": 30, "days": 6}
    first = generate_dataset("small", overrides=overrides)
    second = generate_dataset("small", overrides=overrides)
    assert _frame_digest(first.creators) == _frame_digest(second.creators)
    assert _frame_digest(first.videos) == _frame_digest(second.videos)
    assert _frame_digest(first.video_daily) == _frame_digest(second.video_daily)


def test_long_tail_and_decay_characteristics(small_dataset) -> None:
    """验证长尾分布和总体生命周期衰减特征。"""
    followers = small_dataset.creators["initial_followers"]
    assert followers.quantile(0.95) > followers.median() * 3
    daily = small_dataset.video_daily
    early = daily.loc[daily["days_since_publish"].between(0, 2), "daily_views"].mean()
    late = daily.loc[daily["days_since_publish"].between(14, 21), "daily_views"].mean()
    assert early > late
    breakout_ids = small_dataset.videos.loc[small_dataset.videos["is_breakout"] == 1, "video_id"]
    assert len(breakout_ids) > 0

