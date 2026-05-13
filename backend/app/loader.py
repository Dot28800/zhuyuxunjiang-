# backend/app/loader.py
import os
import json
import logging
import re
import sys
import torch  # 新增：用于判断设备类型

# 获取当前脚本（loader.py）的目录
current_dir = os.path.dirname(os.path.abspath(__file__))
# 找到项目根目录（backend文件夹）
project_root = os.path.dirname(current_dir)  # 从 app 目录回到 backend 目录
# 将项目根目录添加到 Python 路径
sys.path.insert(0, project_root)

import chromadb
from neo4j import GraphDatabase  # 确保 pip install neo4j
from langchain_huggingface import HuggingFaceEmbeddings
from app.config import Config
# 导入多模态模型类 (保留原有逻辑)
from data.models.visual_bge.visual_bge.modeling import Visualized_BGE

logger = logging.getLogger(__name__)


class ResourceLoader:
    _instance = None

    def __new__(cls):
        if cls._instance is None:
            cls._instance = super(ResourceLoader, cls).__new__(cls)
            cls._instance._resources = {
                'raw_docs': {},
                'image_lookup': {},
                'neo4j_driver': None,
                'embedding_model': None,
                'visual_encoder': None,  # 模式三：视觉编码器
                'chroma_client': None
            }
        return cls._instance

    def load_all(self):
        print("\n🛠️  开始装载筑语巡匠核心资源 (模式一 + 模式二 + 模式三集成)...")

        try:
            # 1. 加载文本 Embedding 模型 (用于模式一语义搜索)
            if not self._resources['embedding_model']:
                print("  -> 加载文本 Embedding 模型...")
                self._resources['embedding_model'] = HuggingFaceEmbeddings(
                    model_name=Config.EMBEDDING_MODEL_PATH,
                    model_kwargs={'device': 'cuda' if torch.cuda.is_available() else 'cpu'}
                )

            # 2. ✅ 加载视觉模型 (模式三：BGE-Visualized)
            if not self._resources['visual_encoder']:
                print("  -> 加载视觉多模态模型 (BGE-Visualized)...")
                try:
                    # 核心：使用 Config 中定义的基座路径和权重路径
                    # 确保 Config.VISUAL_MODEL_PATH 指向 "BAAI/bge-base-en-v1.5"
                    # 确保 Config.VISUAL_MODEL_WEIGHTS 指向 ".pth" 文件的绝对路径
                    self._resources['visual_encoder'] = Visualized_BGE(
                        model_name_bge=Config.VISUAL_MODEL_NAME,
                        model_weight=Config.VISUAL_WEIGHT_PATH
                    )
                    self._resources['visual_encoder'].eval()  # 设置为推理模式

                    # 如果有 GPU 则移动到 GPU
                    device = 'cuda' if torch.cuda.is_available() else 'cpu'
                    if device == 'cuda':
                        self._resources['visual_encoder'].cuda()

                    print(f"     ✅ 视觉模型加载成功 (运行设备: {device})")
                except Exception as ve:
                    print(f"     ❌ 视觉模型加载失败: {ve}")
                    logger.error(f"Visual Model Load Error: {str(ve)}")

            # 3. 建立 Neo4j 连接 (模式二：图谱关联)
            if not self._resources['neo4j_driver'] and hasattr(Config, 'NEO4J_URI') and Config.NEO4J_URI:
                print(f"  -> 正在连接 Neo4j 图数据库: {Config.NEO4J_URI}")
                try:
                    self._resources['neo4j_driver'] = GraphDatabase.driver(
                        Config.NEO4J_URI,
                        auth=(Config.NEO4J_USER, Config.NEO4J_PASSWORD)
                    )
                    self._resources['neo4j_driver'].verify_connectivity()
                    print("     ✅ Neo4j 连接成功")
                except Exception as ne:
                    print(f"     ⚠️ Neo4j 连接失败: {ne}")

            # 4. 加载 ChromaDB 客户端 (模式一向量库)
            if not self._resources['chroma_client']:
                print(f"  -> 连接 ChromaDB: {Config.CHROMA_HOST}:{Config.CHROMA_PORT}")
                # 注意：如果 ingest 使用的是 PersistentClient，这里最好也保持一致或使用 HttpClient
                self._resources['chroma_client'] = chromadb.HttpClient(
                    host=Config.CHROMA_HOST,
                    port=Config.CHROMA_PORT
                )

            # 5. 加载并索引 JSON 资源 (支持模式二“以图定块”)
            self._load_json_resources()

            print("🎉 筑语巡匠核心资源装载完毕！\n")

        except Exception as e:
            print(f"❌ 资源装载发生严重错误: {e}")
            logger.error(f"Loader Error: {str(e)}")

    def _load_json_resources(self):
        """保持原样：预加载 JSON 文件并构建映射"""
        standards_path = os.path.join(os.path.dirname(__file__), '..', 'data', 'jsonfile')
        if not os.path.exists(standards_path):
            print(f"⚠️ 未找到标准数据目录: {standards_path}")
            return

        print(f"  -> 扫描标准 JSON 文件中...")
        for file_name in os.listdir(standards_path):
            if file_name.endswith(".json"):
                file_path = os.path.join(standards_path, file_name)
                try:
                    with open(file_path, 'r', encoding='utf-8') as f:
                        data = json.load(f)
                        source = file_name.replace(".json", "")
                        self._resources['raw_docs'][source] = data
                        self._recursive_extract_nodes_by_image(data, source, [])
                except Exception as fe:
                    print(f"     ❌ 加载文件 {file_name} 失败: {fe}")
        print(f"     ✅ 内存索引构建完成，共记录 {len(self._resources['image_lookup'])} 张现场图片锚点")

    def _recursive_extract_nodes_by_image(self, nodes, source, parent_titles):
        """保持原样：递归提取图片锚点"""
        if isinstance(nodes, dict):
            nodes = [nodes]
        for node in nodes:
            current_titles = parent_titles + [node.get('title', '无标题')]
            content = node.get('content', '')
            images = re.findall(r'\[\[IMAGE:(.*?)\]\]', content)
            for img in images:
                self._resources['image_lookup'][img] = {
                    "source": source,
                    "hierarchy": " > ".join(current_titles),
                    "full_node": node
                }
            if node.get('children'):
                self._recursive_extract_nodes_by_image(node['children'], source, current_titles)

    def get_resource(self, key):
        """获取资源句柄"""
        return self._resources.get(key)

    def get_neo4j_session(self):
        """获取 Neo4j 会话"""
        driver = self._resources.get('neo4j_driver')
        if driver:
            return driver.session()
        return None

    def close_all(self):
        """关闭外部连接资源"""
        driver = self._resources.get('neo4j_driver')
        if driver:
            driver.close()
            print("🔒 Neo4j 连接已关闭")