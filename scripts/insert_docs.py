import os
import json
import uuid
from langchain_huggingface import HuggingFaceEmbeddings
from langchain_community.vectorstores import Chroma
from langchain_core.documents import Document

# --- 配置路径 ---
# 确保路径指向你 backend 目录下的模型和数据
BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_DIR = os.path.join(BASE_DIR,  "data", "parsed_json")
MODEL_PATH = os.path.join(BASE_DIR,"backend", "data", "models", "bge-small-zh-v1.5")
CHROMA_PATH = os.path.join(BASE_DIR,"backend", "data", "chroma_db")


def load_bge_model():
    print(f"🚀 正在加载 BGE 文本模型...")
    return HuggingFaceEmbeddings(
        model_name=MODEL_PATH,
        model_kwargs={'device': 'cpu'},
        encode_kwargs={'normalize_embeddings': True}
    )


def extract_chunks(nodes, source_name, parent_titles=[]):
    """
    递归解析 JSON，保留层级结构并提取文本块
    """
    documents = []
    for node in nodes:
        current_titles = parent_titles + [node.get('title', '')]
        content = node.get('content', '').strip()

        # 如果当前节点有内容，则创建一个文档块
        if content:
            # 语义增强：将层级标题拼接到内容前，帮助 BGE 更好地理解上下文
            full_context_text = f"{' > '.join(current_titles)}\n{content}"

            tags_list = [tag for tag in content.split() if "[[IMAGE:" in tag]
            doc = Document(
                page_content=full_context_text,
                metadata={
                    "source": source_name,
                    "title": node.get('title', ''),
                    "hierarchy": " > ".join(current_titles),
                    "level": node.get('level', 0),
                    # 改为存储字符串，Chroma 对字符串的支持最完美
                    "image_tags": ",".join(tags_list) if tags_list else ""
                }
            )
            documents.append(doc)

        # 递归处理子节点
        if node.get('children'):
            documents.extend(extract_chunks(node['children'], source_name, current_titles))

    return documents


def run_ingestion():
    # 1. 初始化模型
    embeddings = load_bge_model()

    # 2. 扫描所有 JSON 文件
    json_files = [f for f in os.listdir(DATA_DIR) if f.endswith('.json')]
    all_docs = []

    for file_name in json_files:
        print(f"📖 正在解析文件: {file_name}")
        file_path = os.path.join(DATA_DIR, file_name)
        with open(file_path, 'r', encoding='utf-8') as f:
            data = json.load(f)
            # 根据你的 JSON 结构，有些是 List，有些是 Dict
            nodes = data if isinstance(data, list) else [data]
            source_label = file_name.replace('.json', '')
            all_docs.extend(extract_chunks(nodes, source_label))

    print(f"📦 共提取出 {len(all_docs)} 个文本块，准备写入 ChromaDB...")

    # 3. 持久化到 ChromaDB
    # 如果路径已存在，Chroma 会自动加载并添加，不会重复创建
    vector_db = Chroma.from_documents(
        documents=all_docs,
        embedding=embeddings,
        persist_directory=CHROMA_PATH
    )

    print(f"✅ 成功！向量数据库已保存至: {CHROMA_PATH}")


if __name__ == "__main__":
    run_ingestion()