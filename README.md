# B站内容生态与创作者成长分析

> 基于 MySQL 8.0、Python 3.11 与 Power BI 的完整数据分析作品集项目。项目默认只使用固定随机种子 42 生成的模拟数据，不爬取 B站、不需要 Cookie、登录状态或私人凭证。

## 项目研究问题

本项目用星型模型和 SQL 分析回答六类问题：内容供给由哪些分区构成；视频发布后的播放如何衰减；投稿频率、单条表现与粉丝增长有什么关系；平台流量是否集中在少数创作者或视频；新创作者同期群如何成长；分区供给份额与用户反馈份额是否匹配。

项目重点展示：数据库设计、脏数据清洗、数据质量检查、复杂 SQL、窗口函数、同期群、集中度、内容机会指数，以及面向 Power BI 的分析集市输出。


## 项目成果

- [Power BI 可编辑源文件](powerbi/bilibili_analysis.pbix)
- [Power BI 完整报告 PDF](outputs/B站内容生态与创作者成长分析_PowerBI报告.pdf)
- [仪表盘设计说明](powerbi/dashboard_design.md)
- [完整项目分析报告](docs/project_report.md)

### Power BI 仪表盘预览

![平台内容生态总览](outputs/powerbi_pages/01_platform_overview.png)

![分区表现分析](outputs/powerbi_pages/02_category_performance.png)

![视频生命周期分析](outputs/powerbi_pages/03_video_lifecycle.png)

![创作者成长分析](outputs/powerbi_pages/04_creator_growth.png)

![生态集中度分析](outputs/powerbi_pages/05_ecosystem_concentration.png)


## 核心业务洞察

### 1. 平台内容供给存在明显分区差异

small 模式共生成 50 名创作者和 1,000 条视频，观察窗口内累计播放量约 250 万，整体综合互动率为 17.39%。知识分区的视频供给占比最高，为 26.9%；动画分区的播放量占比最高，为 29.5%。

### 2. 动画分区存在较明显的内容机会

动画分区的供给占比为 16.6%，播放量占比为 29.5%，需求供给缺口达到 12.90%，内容机会指数为 1.74，说明该分区在模拟数据中表现出“需求较强、供给相对不足”的特征。

相比之下，科技分区的需求供给缺口为 -6.14%，内容机会指数为 0.43，供给增长应更加谨慎。

### 3. 视频流量主要集中在发布初期

示例视频在发布后第 7 天达到观察期最终播放量的 50%。每日新增播放量整体随发布天数衰减，说明视频发布后的前 7 天可能是获得流量和互动的关键运营窗口。

7 日移动平均能够过滤每日波动，更清晰地识别视频热度的总体衰减趋势和短期反弹。

### 4. 投稿频率与粉丝增长存在差异化关系

创作者平均最新粉丝数为 3,023，平均粉丝增长率为 3.94%，月均投稿频率为 10.31，平均爆款率为 9.50%。

散点图显示投稿频率和粉丝增长之间存在一定正向关系，但不同创作者之间差异明显。因此，单纯增加投稿数量并不能保证粉丝持续增长，还需要同时考虑内容质量、分区特征和单条视频表现。

### 5. 平台流量具有一定头部集中现象

头部 1%、5% 和 10% 创作者分别贡献约 21.32%、38.39% 和 51.56% 的播放量，说明少数创作者占据了较大比例的平台流量。

各分区平均 HHI 为 0.253，其中动画分区 HHI 为 0.447，集中度最高；科技分区 HHI 为 0.139，流量分布相对分散。

### 6. 内容四象限可以支持精细化运营

高播放—高互动视频占比约为 29.1%，属于平台核心优质内容；低播放—高互动视频占比约为 21.1%，虽然曝光不足，但用户反馈较好，可以作为增加推荐和流量测试的重点对象。

高播放—低互动视频约占 21.1%，应重点优化内容质量、用户引导和互动设计。

## 业务建议

- 适当增加动画等高机会指数分区的内容供给，同时关注创作者多样性，避免流量过度集中。
- 将视频发布后的前 7 天作为重点运营窗口，集中开展推荐、互动引导和传播活动。
- 对“低播放—高互动”视频增加小规模流量测试，寻找可能被低估的优质内容。
- 对创作者进行分层运营，分别制定新创作者扶持、成长创作者激励和头部创作者维护策略。
- 对“高播放—低互动”视频进一步分析标题、内容质量和用户反馈，避免只追求播放量。

> 注意：以上结论基于固定随机种子 42 生成的模拟数据，主要用于展示分析流程和方法，不代表 B站真实经营情况。


## 目录结构

```text
bilibili-content-ecosystem-analysis/
├─ config/config.yaml              # 三种规模、分区参数、质量阈值和导出映射
├─ data/raw/                       # 带少量缺失/重复/异常的 staging CSV
├─ data/processed/                 # Python 生成的清洁基准数据，用于测试
├─ data/sample/                    # 可提交的小样例
├─ sql/00...13                     # 按编号执行的建模、清洗、检查与分析 SQL
├─ src/                            # 生成、连接、导入、质量检查和导出程序
├─ tests/                          # pytest 可复现性及业务约束测试
├─ docs/                           # 设计、字典、分析框架、报告和 SQL 题库
├─ outputs/                        # Power BI 直接读取的 UTF-8 BOM CSV
└─ powerbi/dashboard_design.md     # 五页仪表板方案
```

## 数据规模

| 规模 | 创作者 | 视频 | 观察天数 |
|---|---:|---:|---:|
| small | 50 | 1,000 | 30 |
| medium | 500 | 10,000 | 60 |
| large | 2,000 | 50,000 | 90 |

日度事实表行数与视频发布日期有关，不一定等于“视频数 × 天数”。`large` 可能生成数百万行，请预留足够内存和 MySQL 磁盘空间。

## 从零开始运行

以下命令均在本项目根目录执行。推荐 Python 3.11；MySQL 需为 8.0，并确保 `mysql` 命令可用。

### 1. 安装 Python 依赖

PowerShell：

```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
```

macOS/Linux：

```bash
python3.11 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
```

### 2. 创建 `.env`

```powershell
Copy-Item .env.example .env
```

编辑 `.env`，填写本地 MySQL 用户和密码。代码只从环境变量读取连接信息，不写死凭证。默认数据库名是 `bilibili_analysis`；如修改名称，还需要同步修改 SQL 文件顶部的 `USE bilibili_analysis`。

### 3. 生成 small 模拟数据

```powershell
python -m src.generate_synthetic_data --scale small
```

命令会生成：

- `data/raw/stg_*.csv`：主动包含少量缺失、重复、负数和累计回退；
- `data/processed/*.csv`：没有注入异常的清洁基准，用于 pytest 和本地质量检查。

可将 `small` 替换为 `medium` 或 `large`。固定种子 42 保证同配置结果一致。

### 4. 创建数据库和表

推荐由导入程序按编号自动执行 00—03 号 SQL：

```powershell
python -m src.load_to_mysql --scale small --initialize
```

此命令同时导入 staging CSV。若希望手工练习 SQL，可依次运行：

```powershell
Get-Content -Raw sql/00_create_database.sql | mysql -u root -p
Get-Content -Raw sql/01_create_staging_tables.sql | mysql -u root -p --default-character-set=utf8mb4
Get-Content -Raw sql/02_create_core_tables.sql | mysql -u root -p --default-character-set=utf8mb4
Get-Content -Raw sql/03_constraints_indexes.sql | mysql -u root -p --default-character-set=utf8mb4
```

### 5. 导入数据

若第 4 步已使用 `--initialize`，数据已经导入。单独重新导入 staging：

```powershell
python -m src.load_to_mysql --scale small
```

默认先清空 staging，避免跨次运行形成非预期重复；`--append` 仅用于专门测试增量导入。

### 6. 执行数据清洗和质量检查

```powershell
Get-Content -Raw sql/04_data_cleaning.sql | mysql -u root -p --default-character-set=utf8mb4
Get-Content -Raw sql/05_data_quality_checks.sql | mysql -u root -p --default-character-set=utf8mb4
```

也可在导入时一步完成清洗、质量视图和 Power BI 视图：

```powershell
python -m src.load_to_mysql --scale small --initialize --clean
```

### 7. 执行分析 SQL

`sql/06_basic_analysis.sql` 到 `sql/12_content_matrix.sql` 均可独立执行；13 号文件创建稳定分析视图。

```powershell
Get-Content -Raw sql/06_basic_analysis.sql | mysql -u root -p bilibili_analysis --default-character-set=utf8mb4
# 按顺序继续执行 07 到 12
Get-Content -Raw sql/13_create_analysis_views.sql | mysql -u root -p bilibili_analysis --default-character-set=utf8mb4
```

### 8. 运行测试

```powershell
python -m pytest -q
python -m src.run_quality_checks --source csv --fail-on-error
python -m src.run_quality_checks --source mysql --fail-on-error
```

第一条覆盖主键、外键、非负、累计单调、互动合理性、small/medium 配置和固定种子。第二条无需 MySQL；第三条检查 MySQL 正式层。

### 9. 导出 Power BI 结果

```powershell
python -m src.export_analysis_marts
```

输出八个 UTF-8 BOM CSV 到 `outputs/`：

- `platform_overview.csv`
- `category_performance.csv`
- `video_lifecycle.csv`
- `creator_performance.csv`
- `creator_cohort.csv`
- `ecosystem_concentration.csv`
- `content_matrix.csv`
- `data_quality_report.csv`

Power BI 选择“获取数据 → 文本/CSV”，导入这些文件即可。推荐在 Power Query 中把日期列设为“日期”，比率设为“小数”。

## 一条命令的推荐流程

```powershell
python -m src.generate_synthetic_data --scale small
python -m pytest -q
python -m src.load_to_mysql --scale small --initialize --clean
python -m src.run_quality_checks --source mysql --fail-on-error
python -m src.export_analysis_marts
```

## 导入真实 CSV 的预留接口

不修改核心分析即可替换数据源：将真实数据清洗为 `data/raw/stg_category.csv`、`stg_creator.csv`、`stg_video.csv`、`stg_video_daily.csv`、`stg_creator_daily.csv` 的列结构，再运行 `load_to_mysql` 和 04 号 SQL。字段契约见 [数据字典](docs/data_dictionary.md)。真实数据必须来自合法授权的公开导出或自有数据，不建议直接爬取平台。

## 设计亮点

- 播放和粉丝基础用对数正态/帕累托分布形成长尾；分区、质量、粉丝与随机爆款共同影响表现。
- 视频日播放服从带周末修正的指数衰减，互动以播放为上界生成。
- staging 无业务约束，用来练习真实的去重、空值、外键和异常值处理。
- 正式层累计互动不信任原始累计值，而是用 `SUM OVER` 对清洁后的日增量重建。
- 视图输出稳定字段，CSV 与 Power BI 页面一一对应。

## 项目局限

- 模拟数据用于演示分析方法，不能代表 B站真实运营结论，也不应外推真实用户行为。
- 没有用户级观看、曝光、推荐位、完播率和搜索数据，因此无法进行严格因果推断或推荐算法评估。
- 当前“最终播放量”是观察窗口内的最后累计值，窗口较短的视频会有右删失偏差。
- 综合互动率将六种互动直接相加，可能存在同一用户重复行为；业务落地时应按目标配置权重。
- HHI 以播放量为份额计算；它衡量集中度，不自动等同于竞争问题。

更多内容见 [数据库设计](docs/database_design.md)、[指标字典](docs/metric_dictionary.md)、[分析框架](docs/analysis_framework.md) 与 [项目报告](docs/project_report.md)。

