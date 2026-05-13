# 筑语巡匠（Zhuyu Xunjiang）

面向工地施工装配过程与验收规范的智能助手工具，包含智能问答、备忘录提醒和现场工具集成能力。

## 核心能力

- 智能问答助手：基于 RAG（检索增强生成）与知识图谱推理
- 规范知识检索：支持向量检索与多源知识参考
- 每日智能总结：对用户任务与记录进行汇总
- 用户备忘录：支持事务时间设置与提醒
- 施工现场工具：语音唤醒、指南针、水平仪、垂直仪、天气预报

## 技术栈

- 前端：Flutter
- 后端：Python + Flask
- 部署：Docker（如使用）
- 数据与检索：Chroma（向量库）、Neo4j（知识图谱）

## 项目结构

```text
.
├─ frontend/          # Flutter 客户端
├─ backend/           # Flask 后端服务
├─ scripts/           # 知识处理/导入脚本
└─ README.md
```

## 本地运行（开发模式）

### 1) 后端

1. 进入后端目录
2. 创建并激活 Python 虚拟环境
3. 安装依赖
4. 配置环境变量（建议在 `backend/` 下创建 `.env`）
5. 启动服务

参考命令（Windows PowerShell）：

```powershell
cd backend
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
python run.py
```

默认监听：`http://127.0.0.1:5000`

### 2) 前端

```powershell
cd frontend
flutter pub get
flutter run
```

## 后端环境变量示例

请根据实际环境配置（以下仅示例字段）：

```env
SECRET_KEY=your_secret
FLASK_ENV=development
FLASK_DEBUG=True
DATABASE_URI=mysql+pymysql://user:password@127.0.0.1:3306/zhuyu_business

DASHSCOPE_API_KEY=your_key
AIHUBMIX_API_KEY=your_key

HEFENG_WEATHER_ID=your_id
HEFENG_WEATHER_KEY=your_key

CHROMA_HOST=127.0.0.1
CHROMA_PORT=8001
CHROMA_PATH=data/models/chroma_db

NEO4J_URI=bolt://127.0.0.1:7688
NEO4J_USER=neo4j
NEO4J_PASSWORD=your_password
```

## Docker 说明

当前仓库以本地开发结构为主；若你使用 Docker 部署，可补充 `Dockerfile` / `docker-compose.yml` 到仓库根目录，并在本 README 增加对应启动命令。

## 开源说明

本项目用于学习、研究与竞赛展示。若你计划商用，请先确认第三方模型、数据与服务条款。
