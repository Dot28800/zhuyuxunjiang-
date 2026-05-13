# backend/app/__init__.py
import os

from flask import Flask, send_from_directory
from flask_cors import CORS
import logging

# 1. 导入配置和扩展
from .config import Config
from .extensions import db, bcrypt, migrate
from .loader import ResourceLoader  # 确保路径正确
import atexit

def create_app(config_class=Config):
    app = Flask(__name__)
    app.config.from_object(config_class)

    # 2. 初始化扩展
    db.init_app(app)
    bcrypt.init_app(app)
    migrate.init_app(app, db)

    # 3. 开启CORS
    CORS(app, resources={r"/api/*": {"origins": "*"}})

    @app.route('/assets/images/<path:filename>')
    def serve_images(filename):
        return send_from_directory(
            os.path.join(app.root_path, '../data/assets/images'),
            filename
        )

    @app.route('/assets/uploads/<path:filename>')
    def serve_uploads(filename):
        return send_from_directory(
            os.path.join(app.root_path, '../data/assets/uploads'),
            filename
        )

    @app.route('/assets/profiles/<path:filename>')
    def serve_profiles(filename):
        return send_from_directory(
            os.path.join(app.root_path, '../data/assets/profiles'),
            filename
        )
    # --- 核心修改：资源加载逻辑 ---
    # 获取单例实例
    resource_loader = ResourceLoader()
    atexit.register(resource_loader.close_all)
    with app.app_context():
        try:
            # 执行核心资源装载（含 BGE、Chroma、Neo4j 和内存 KV 索引）
            resource_loader.load_all()
            # 将加载好的资源挂载到 app 对象上，方便在 view 中通过 current_app.resources 获取
            app.resources = resource_loader
            print("🚀 [System] 核心资源与内存索引已成功挂载至 Flask App")
        except Exception as e:
            app.logger.error(f"❌ 核心资源加载失败: {e}")
            # 如果是开发环境，建议 raise 出来以便排查
            if app.config.get('FLASK_DEBUG'):
                raise e



    # 5. 注册蓝图
    with app.app_context():
        from . import models
        from .auth import auth_bp
        app.register_blueprint(auth_bp, url_prefix='/api')

        from .assistant.routes import assistant_bp
        app.register_blueprint(assistant_bp, url_prefix='/api/assistant')

        from .weather.routes import  weather_bp
        app.register_blueprint(weather_bp,url_prefix='/api/weather')

        from .memo.routes import memo_bp
        app.register_blueprint(memo_bp, url_prefix='/api/memo')
    return app