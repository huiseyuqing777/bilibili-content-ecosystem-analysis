-- 00：创建数据库。若修改 .env 中 MYSQL_DATABASE，请同步替换后续 SQL 的 USE 语句。
CREATE DATABASE IF NOT EXISTS bilibili_analysis
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE bilibili_analysis;

