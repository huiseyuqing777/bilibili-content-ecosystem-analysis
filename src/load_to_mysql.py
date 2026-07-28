"""将 staging CSV 导入 MySQL，并可按编号初始化与清洗数据库。"""

from __future__ import annotations

import argparse
import logging
from pathlib import Path
from typing import Any

import pandas as pd
from sqlalchemy import Engine, text
from sqlalchemy.exc import SQLAlchemyError

from src.database import (
    DEFAULT_CONFIG_PATH,
    PROJECT_ROOT,
    create_mysql_engine,
    execute_sql_file,
    load_config,
    test_connection,
)
from src.generate_synthetic_data import STAGING_FILE_MAP

LOGGER = logging.getLogger(__name__)
TABLE_NAME_MAP = {
    "categories": "stg_category",
    "creators": "stg_creator",
    "videos": "stg_video",
    "video_daily": "stg_video_daily",
    "creator_daily": "stg_creator_daily",
}


def initialize_schema(config_path: Path | str) -> None:
    """执行 00—03 号 SQL，创建数据库、staging、正式表和索引。"""
    sql_dir = PROJECT_ROOT / "sql"
    server_engine = create_mysql_engine(config_path, include_database=False)
    execute_sql_file(server_engine, sql_dir / "00_create_database.sql")
    server_engine.dispose()
    database_engine = create_mysql_engine(config_path)
    for filename in (
        "01_create_staging_tables.sql",
        "02_create_core_tables.sql",
        "03_constraints_indexes.sql",
    ):
        execute_sql_file(database_engine, sql_dir / filename)
    database_engine.dispose()


def _normalize_dataframe(frame: pd.DataFrame) -> pd.DataFrame:
    """把 pandas 的 NaN 转为数据库可识别的 NULL。"""
    return frame.astype(object).where(pd.notna(frame), None)


def load_staging_csvs(
    engine: Engine,
    raw_dir: Path,
    *,
    chunksize: int = 10_000,
    replace: bool = True,
) -> dict[str, int]:
    """以批次方式导入 staging CSV，并返回各表写入行数。"""
    counts: dict[str, int] = {}
    for logical_name, filename in STAGING_FILE_MAP.items():
        csv_path = raw_dir / filename
        if not csv_path.exists():
            raise FileNotFoundError(f"缺少原始数据文件：{csv_path}")
        table_name = TABLE_NAME_MAP[logical_name]
        if replace:
            with engine.begin() as connection:
                connection.execute(text(f"TRUNCATE TABLE `{table_name}`"))
        row_count = 0
        for chunk in pd.read_csv(csv_path, chunksize=chunksize, encoding="utf-8-sig"):
            normalized = _normalize_dataframe(chunk)
            normalized.to_sql(
                table_name,
                con=engine,
                if_exists="append",
                index=False,
                chunksize=min(chunksize, 2_000),
                method="multi",
            )
            row_count += len(normalized)
        counts[table_name] = row_count
        LOGGER.info("导入 %-24s %d 行", table_name, row_count)
    return counts


def clean_and_build_views(engine: Engine) -> None:
    """执行清洗、质量报告以及分析视图 SQL。"""
    sql_dir = PROJECT_ROOT / "sql"
    for filename in (
        "04_data_cleaning.sql",
        "05_data_quality_checks.sql",
        "13_create_analysis_views.sql",
    ):
        execute_sql_file(engine, sql_dir / filename)


def parse_args() -> argparse.Namespace:
    """解析命令行参数。"""
    parser = argparse.ArgumentParser(description="导入模拟数据到 MySQL 8.0")
    parser.add_argument("--scale", choices=["small", "medium", "large"], default="small")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG_PATH)
    parser.add_argument("--initialize", action="store_true", help="执行 00—03 号建库建表 SQL")
    parser.add_argument("--clean", action="store_true", help="执行 04、05、13 号 SQL")
    parser.add_argument("--append", action="store_true", help="不清空 staging；通常不建议使用")
    parser.add_argument("--chunksize", type=int, default=10_000)
    return parser.parse_args()


def main() -> None:
    """命令行入口。"""
    logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")
    args = parse_args()
    try:
        config: dict[str, Any] = load_config(args.config)
        if args.initialize:
            initialize_schema(args.config)
        engine = create_mysql_engine(args.config)
        test_connection(engine)
        raw_dir = PROJECT_ROOT / config["paths"]["raw"]
        counts = load_staging_csvs(
            engine,
            raw_dir,
            chunksize=args.chunksize,
            replace=not args.append,
        )
        if args.clean:
            clean_and_build_views(engine)
        engine.dispose()
        LOGGER.info("导入完成：%s", counts)
    except (OSError, ValueError, KeyError, SQLAlchemyError) as exc:
        LOGGER.exception("MySQL 导入失败：%s", exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    main()

