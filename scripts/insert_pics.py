# scripts/ingest_images.py
import os
import sys
import torch
from tqdm import tqdm
from PIL import Image

# 将后端根目录加入路径，确保能导入 app 和 core
sys.path.append(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.loader import ResourceLoader
from app.config import Config


def ingest_standard_images():
    print("🚀 开始执行：标准图库向量化入库...")

    # 1. 初始化资源加载器
    loader = ResourceLoader()
    loader.load_all()  # 这会初始化 visual_encoder 和 chroma_client

    visual_encoder = loader.get_resource('visual_encoder')
    chroma_client = loader.get_resource('chroma_client')

    if not visual_encoder:
        print("❌ 错误：未检测到 visual_encoder，请检查 Config 中的模型路径。")
        return

    # 2. 获取或创建图片向量集合
    # 注意：这里我们创建一个专门存图片的 collection，与存条文的分开
    collection_name = "image_knowledge_base"
    try:
        # 如果已存在则删除重建（或者使用 get_collection 增量更新）
        chroma_client.delete_collection(name=collection_name)
    except:
        pass

    collection = chroma_client.create_collection(
        name=collection_name,
        metadata={"hnsw:space": "cosine"}  # 使用余弦相似度
    )

    # 3. 指定图片存放路径 (假设在 data/standards/images)
    image_dir = os.path.join(os.path.dirname(__file__), '..', 'data', 'assets', 'images')
    if not os.path.exists(image_dir):
        print(f"❌ 错误：图片目录不存在: {image_dir}")
        return

    # 4. 遍历图片并提取向量
    image_files = [f for f in os.listdir(image_dir) if f.lower().endswith(('.png', '.jpg', '.jpeg'))]
    print(f"📦 发现 {len(image_files)} 张标准图片，准备处理...")

    ids = []
    embeddings = []
    metadatas = []

    for img_name in tqdm(image_files):
        img_path = os.path.join(image_dir, img_name)

        try:
            # 使用 Visualized_BGE 提取视觉向量
            with torch.no_grad():
                # 注意：Visualized_BGE.encode 同时支持 text 和 image
                # 这里只传 image 得到该图片的纯视觉语义向量
                img_emb = visual_encoder.encode(image=img_path)

            ids.append(img_name)
            embeddings.append(img_emb.tolist()[0])
            # 元数据可以存入构件名称，方便后续联动图谱
            metadatas.append({
                "source": "standard_library",
                "file_name": img_name,
                "category": img_name.split('_')[0]  # 假设命名规范是“分类_名称.png”
            })

            # 批量写入（每 50 张写一次，防止内存占用过高）
            if len(ids) >= 50:
                collection.add(ids=ids, embeddings=embeddings, metadatas=metadatas)
                ids, embeddings, metadatas = [], [], []

        except Exception as e:
            print(f"⚠️ 处理图片 {img_name} 失败: {e}")

    # 写入剩余数据
    if ids:
        collection.add(ids=ids, embeddings=embeddings, metadatas=metadatas)

    print(f"✅ 入库完成！共索引 {collection.count()} 张图片。")


if __name__ == "__main__":
    ingest_standard_images()