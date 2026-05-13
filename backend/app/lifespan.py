# app/lifespan.py
from contextlib import asynccontextmanager
from core.loader import ResourceLoader


@asynccontextmanager
async def lifespan(app):
    # 1. 启动时执行所有资源挂载和索引构建
    loader = ResourceLoader()
    loader.load_all()

    yield  # 这里是应用运行期间

    # 2. 关闭时释放连接
    loader.close_all()