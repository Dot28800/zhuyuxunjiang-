# backend/app/config.py
import os
from dotenv import load_dotenv

# 定位到项目根目录的 .env 文件
# 我们假设 run.py 在 backend/ 目录的上一级，所以 .env 也在那里
# 如果您的 .env 和 run.py 在同一个 backend 文件夹，请使用 load_dotenv()
load_dotenv()


class Config:
    # Flask & Application
    SECRET_KEY = os.getenv('SECRET_KEY')
    FLASK_ENV = os.getenv('FLASK_ENV', 'development')
    FLASK_DEBUG = os.getenv('FLASK_DEBUG', 'True') == 'True'
    REDIS_URL=os.getenv('REDIS_URL')
    # Database
    SQLALCHEMY_DATABASE_URI = os.getenv('DATABASE_URI','mysql+pymysql://root:yyt135781012@127.0.0.1:3307/zhuyu_business')
    SQLALCHEMY_TRACK_MODIFICATIONS = False

    # JWT
    JWT_EXPIRATION_HOURS = int(os.getenv('JWT_EXPIRATION_HOURS', 24))

    # SMS Service (Aliyun)
    ALIYUN_ACCESS_KEY_ID = os.getenv('ALIYUN_ACCESS_KEY_ID')
    ALIYUN_ACCESS_KEY_SECRET = os.getenv('ALIYUN_ACCESS_KEY_SECRET')
    ALIYUN_VOICE_APP_KEY=os.getenv('ALIYUN_VOICE_APP_KEY')
    SMS_SIGNATURE_NAME = os.getenv('SMS_SIGNATURE_NAME')
    SMS_REGISTER_TEMPLATE_CODE = os.getenv('SMS_REGISTER_TEMPLATE_CODE')

    # --- 新增：AI 核心模型 API Keys (从环境变量获取) ---
    DASHSCOPE_API_KEY = os.environ.get('DASHSCOPE_API_KEY')
    AIHUBMIX_API_KEY = os.environ.get('AIHUBMIX_API_KEY')
    HEFENG_WEATHER_ID=os.getenv('HEFENG_WEATHER_ID')
    HEFENG_WEATHER_KEY=os.getenv('HEFENG_WEATHER_KEY')
    # --- 新增：向量库 & 图谱配置 ---
    CHROMA_HOST = os.getenv('CHROMA_HOST', '127.0.0.1')
    CHROMA_PORT = int(os.getenv('CHROMA_PORT', 8001))
    CHROMA_PATH=os.getenv('CHROMA_PATH',"data/models/chroma_db")
    NEO4J_URI = os.getenv('NEO4J_URI', 'bolt://127.0.0.1:7688')
    NEO4J_USER = os.getenv('NEO4J_USER', 'neo4j')
    NEO4J_PASSWORD = os.environ.get('NEO4J_PASSWORD', 'zhuyuxunjiang')

    # --- 新增：本地资源路径 ---
    # 使用 base_dir 确保路径在服务器上始终正确
    BASE_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    EMBEDDING_MODEL_PATH = os.path.join(BASE_DIR, os.getenv('EMBEDDING_MODEL_PATH', 'data/models/bge-small-zh-v1.5'))
    VISUAL_MODEL_PATH = os.path.join(BASE_DIR, os.getenv('VISUAL_MODEL_PATH', 'data/models/visual_bge'))
    VISUAL_MODEL_NAME=os.getenv("VISUAL_MODEL_NAME","BAAI/bge-base-en-v1.5")
    VISUAL_WEIGHT_PATH=os.path.join(BASE_DIR,os.getenv("VISUAL_WEIGHT_PATH","data/models/bge/Visualized_base_en_v1.5.pth"))
    JSON_DATA_DIR = os.path.join(BASE_DIR, os.getenv('JSON_DATA_PATH', 'data/jsonfile'))


