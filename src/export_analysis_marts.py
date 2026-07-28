"""把 MySQL 分析视图导出为 Power BI 可直接读取的 CSV。"""

from __future__ import annotations

import argparse
import logging
import re
from pathlib import Path

import pandas as pd
from sqlalchemy import inspect, text
from sqlalchemy.exc import SQLAlchemyError

from src.database import DEFAULT_CONFIG_PATH, PROJECT_ROOT, create_mysql_engine, load_config

LOGGER = logging.getLogger(__name__)
SAFE_IDENTIFIER = re.compile(r"^[a-zA-Z_][a-zA-Z0-9_]*$")


def export_marts(config_path: Path | str = DEFAULT_CONFIG_PATH) -> dict[str, int]:
    """按 config.yaml 中的白名单视图导出全部分析集市。"""
    config = load_config(config_path)
    engine = create_mysql_engine(config_path)
    output_dir = PROJECT_ROOT / config["paths"]["outputs"]
    output_dir.mkdir(parents=True, exist_ok=True)
    exported: dict[str, int] = {}
    try:
        available_views = set(inspect(engine).get_view_names())
        with engine.connect() as connection:
            for output_name, view_name in config["exports"].items():
                if not SAFE_IDENTIFIER.fullmatch(view_name) or view_name not in available_views:
                    raise ValueError(f"配置中的视图不存在或名称不安全：{view_name}")
                frame = pd.read_sql(text(f"SELECT * FROM `{view_name}`"), connection)
                output_path = output_dir / f"{output_name}.csv"
                frame.to_csv(output_path, index=False, encoding="utf-8-sig", date_format="%Y-%m-%d")
                exported[output_name] = len(frame)
                LOGGER.info("导出 %-28s %d 行", output_path.name, len(frame))
        return exported
    finally:
        engine.dispose()


def parse_args() -> argparse.Namespace:
    """解析命令行参数。"""
    parser = argparse.ArgumentParser(description="导出 Power BI 分析集市")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG_PATH)
    return parser.parse_args()


def main() -> None:
    """命令行入口。"""
    logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")
    args = parse_args()
    try:
        rows = export_marts(args.config)
        LOGGER.info("全部导出完成：%s", rows)
    except (OSError, ValueError, KeyError, SQLAlchemyError) as exc:
        LOGGER.exception("分析集市导出失败：%s", exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    main()

