"""数据库连接、配置读取和 SQL 文件执行工具。"""

from __future__ import annotations

import logging
import os
from pathlib import Path
from typing import Any
from urllib.parse import quote_plus

import yaml
from dotenv import load_dotenv
from sqlalchemy import Engine, create_engine, text
from sqlalchemy.exc import SQLAlchemyError

LOGGER = logging.getLogger(__name__)
PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CONFIG_PATH = PROJECT_ROOT / "config" / "config.yaml"


def load_config(config_path: Path | str = DEFAULT_CONFIG_PATH) -> dict[str, Any]:
    """读取 YAML 配置并返回字典。"""
    path = Path(config_path)
    if not path.exists():
        raise FileNotFoundError(f"配置文件不存在：{path}")
    with path.open("r", encoding="utf-8") as file:
        config = yaml.safe_load(file)
    if not isinstance(config, dict):
        raise ValueError("config.yaml 顶层必须是映射结构")
    return config


def get_database_settings(config: dict[str, Any]) -> dict[str, Any]:
    """从环境变量读取数据库参数，避免在代码中保存凭证。"""
    load_dotenv(PROJECT_ROOT / ".env")
    db_config = config["database"]
    settings = {
        "host": os.getenv(db_config["host_env"], "127.0.0.1"),
        "port": int(os.getenv(db_config["port_env"], "3306")),
        "user": os.getenv(db_config["user_env"], "root"),
        "password": os.getenv(db_config["password_env"], ""),
        "database": os.getenv(db_config["database_env"], "bilibili_analysis"),
        "charset": os.getenv(db_config["charset_env"], "utf8mb4"),
    }
    if not settings["user"]:
        raise ValueError("MYSQL_USER 不能为空")
    return settings


def create_mysql_engine(
    config_path: Path | str = DEFAULT_CONFIG_PATH,
    *,
    include_database: bool = True,
) -> Engine:
    """创建参数化 SQLAlchemy Engine；密码会进行 URL 编码。"""
    config = load_config(config_path)
    settings = get_database_settings(config)
    database_part = f"/{settings['database']}" if include_database else ""
    url = (
        f"mysql+pymysql://{quote_plus(str(settings['user']))}:"
        f"{quote_plus(str(settings['password']))}@{settings['host']}:"
        f"{settings['port']}{database_part}?charset={settings['charset']}"
    )
    return create_engine(url, pool_pre_ping=True, future=True)


def split_sql_statements(sql_text: str) -> list[str]:
    """拆分本项目不含存储过程的 SQL 文件，并忽略纯注释行。"""
    active_lines = [
        line for line in sql_text.splitlines() if not line.lstrip().startswith("--")
    ]
    return [part.strip() for part in "\n".join(active_lines).split(";") if part.strip()]


def execute_sql_file(engine: Engine, sql_path: Path | str) -> None:
    """在一个事务中依次执行 SQL 文件中的语句。"""
    path = Path(sql_path)
    if not path.exists():
        raise FileNotFoundError(f"SQL 文件不存在：{path}")
    statements = split_sql_statements(path.read_text(encoding="utf-8"))
    LOGGER.info("执行 SQL 文件 %s，共 %d 条语句", path.name, len(statements))
    try:
        with engine.begin() as connection:
            for statement in statements:
                connection.execute(text(statement))
    except SQLAlchemyError:
        LOGGER.exception("执行 SQL 文件失败：%s", path)
        raise


def test_connection(engine: Engine) -> None:
    """执行轻量查询验证数据库连接。"""
    try:
        with engine.connect() as connection:
            connection.execute(text("SELECT 1"))
    except SQLAlchemyError:
        LOGGER.exception("MySQL 连接失败，请检查 .env 和服务状态")
        raise

