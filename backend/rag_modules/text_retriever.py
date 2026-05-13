import logging
from flask import current_app

logger = logging.getLogger(__name__)


class TextRetriever:
    """
    筑语巡匠 - 语义检索原子模块
    负责与 ChromaDB 交互，实现规程条文的精准定位
    """

    def __init__(self):
        # 1. 获取 loader 挂载的资源
        # 对应 loader.py 中的: self._resources['embedding_model'] 和 self._resources['chroma_client']
        self.loader = current_app.resources
        self.embedding_model = self.loader.get_resource('embedding_model')
        self.chroma_client = self.loader.get_resource('chroma_client')

        # 2. 获取对应的 Collection (默认名为 langchain，与 ingest 脚本保持一致)
        try:
            self.collection = self.chroma_client.get_collection(name="langchain")
        except Exception as e:
            logger.error(f"❌ 无法获取 Chroma Collection: {e}")
            self.collection = None

    def search(self, query, top_k=3, source_filter=None, score_threshold=0.6):
        """
        核心检索方法：支持内容去重并返回有效的前 top_k 条结果
        """
        if not self.collection:
            return []

        # 1. 将提问转化为向量
        query_vector = self.embedding_model.embed_query(query)

        # 2. 构造过滤条件
        where_meta = {}
        if source_filter:
            where_meta["source"] = source_filter

        # 3. 执行检索
        # 注意：为了保证去重后还能凑够 top_k 条，我们初始检索数量可以放大一点（如 top_k * 2）
        fetch_count = top_k * 2
        results = self.collection.query(
            query_embeddings=[query_vector],
            n_results=fetch_count,
            where=where_meta if where_meta else None,
            include=["documents", "metadatas", "distances"]
        )

        # 4. 结构化处理并去重
        final_docs = []
        seen_contents = set()  # 用于内容去重

        for i in range(len(results['documents'][0])):
            # 如果已经拿够了需要的数量，直接跳出循环
            if len(final_docs) >= top_k:
                break

            distance = results['distances'][0][i]
            # 过滤关联度过低的内容
            if distance > score_threshold + 0.5:
                continue

            content = results['documents'][0][i]

            # ✅ 核心去重逻辑：基于内容的哈希或简化文本判断重复
            # 也可以使用 results['ids'][0][i] 进行 ID 去重
            content_snippet = content.strip()
            if content_snippet in seen_contents:
                continue

            seen_contents.add(content_snippet)
            metadata = results['metadatas'][0][i]

            final_docs.append({
                "id": results['ids'][0][i],
                "content": content,
                "source": metadata.get("source"),
                "title": metadata.get("title"),
                "hierarchy": metadata.get("hierarchy"),
                "level": metadata.get("level"),
                "image_tags": metadata.get("image_tags", ""),
                "score": round(distance, 4)
            })

        return final_docs

    def get_by_source(self, source_name):
        """
        快速获取某个标准下的所有索引内容 (用于模式一的目录浏览辅助)
        """
        return self.collection.get(where={"source": source_name})