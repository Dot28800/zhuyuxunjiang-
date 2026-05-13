import os
import json
import uuid

import chromadb
from langchain_huggingface import HuggingFaceEmbeddings
from langchain_community.vectorstores import Chroma
from langchain_core.documents import Document


BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_DIR = os.path.join(BASE_DIR,  "backend", "data", "jsonfile")
MODEL_PATH = os.path.join(BASE_DIR,"backend", "data", "models", "bge-small-zh-v1.5")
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

    embeddings = load_bge_model()

    # 1️⃣ 连接 Chroma Server
    print("🔌 正在连接 Chroma Server...")
    client = chromadb.HttpClient(host="localhost", port=8001)

    collection = client.get_or_create_collection(name="langchain")

    # 2️⃣ 解析 JSON
    json_files = [f for f in os.listdir(DATA_DIR) if f.endswith('.json')]
    all_docs = []

    for file_name in json_files:
        print(f"📖 正在解析文件: {file_name}")
        file_path = os.path.join(DATA_DIR, file_name)
        with open(file_path, 'r', encoding='utf-8') as f:
            data = json.load(f)
            nodes = data if isinstance(data, list) else [data]
            source_label = file_name.replace('.json', '')
            all_docs.extend(extract_chunks(nodes, source_label))

    print(f"📦 共提取 {len(all_docs)} 个文本块")

    # 3️⃣ 生成向量并写入 Server
    documents = []
    metadatas = []
    ids = []
    embeddings_list = []

    for doc in all_docs:
        ids.append(str(uuid.uuid4()))
        documents.append(doc.page_content)
        metadatas.append(doc.metadata)
        embeddings_list.append(
            embeddings.embed_query(doc.page_content)
        )

    collection.add(
        documents=documents,
        metadatas=metadatas,
        ids=ids,
        embeddings=embeddings_list
    )

    print("✅ 数据成功写入 Chroma Server")

if __name__ == "__main__":
    run_ingestion()