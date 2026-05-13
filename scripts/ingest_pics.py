# backend/scripts/ingest_vision.py
import os
import sys
import torch
from tqdm import tqdm

# 将父目录加入路径，以便导入 app.loader
sys.path.append(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.loader import ResourceLoader


def run_visual_ingestion():
    """将标准图片库转化为向量存入 ChromaDB"""
    # 1. 强制设置镜像环境 (针对国内服务器)
    os.environ["HF_ENDPOINT"] = "https://hf-mirror.com"

    # 2. 获取资源
    loader = ResourceLoader()
    loader.load_all()  # 这会触发 visual_encoder 的加载

    encoder = loader.get_resource('visual_encoder')
    chroma_client = loader.get_resource('chroma_client')

    if not encoder:
        print("❌ 错误：视觉模型加载失败，请检查 .pth 路径。")
        return

    # 3. 创建或获取视觉专用集合 (Collection)
    # 名字固定为 'vision_kb'，方便后续检索
    collection = chroma_client.get_or_create_collection(name="vision_kb")

    # 4. 扫描图片库文件夹
    # 建议你的标准图片放在 data/standards/images
    image_dir = os.path.join(os.path.dirname(os.path.dirname(__file__)), "data/assets/images")
    if not os.path.exists(image_dir):
        os.makedirs(image_dir)
        print(f"⚠️ 请将标准图片放入此文件夹: {image_dir}")
        return

    image_files = [f for f in os.listdir(image_dir) if f.lower().endswith(('.png', '.jpg', '.jpeg'))]
    print(f"🚀 准备处理 {len(image_files)} 张图片...")

    # 5. 循环处理
    for img_name in tqdm(image_files):
        img_path = os.path.join(image_dir, img_name)

        try:
            with torch.no_grad():
                # 使用 Visualized_BGE 提取视觉特征 (向量)
                # 只有图片输入，没有文本。这就是纯视觉索引。
                img_emb = encoder.encode(image=img_path)

            # 将向量存入 ChromaDB
            # ID 使用文件名，这样检索到 ID 后我们就能直接定位图片
            collection.add(
                ids=[img_name],
                embeddings=[img_emb.tolist()[0]],
                metadatas=[{"source": "expert_standard_images", "path": img_path}]
            )
        except Exception as e:
            print(f"   ❌ 处理图片 {img_name} 失败: {e}")

    print(f"\n✅ 视觉知识库构建完成！共计 {collection.count()} 个锚点。")


if __name__ == "__main__":
    run_visual_ingestion()