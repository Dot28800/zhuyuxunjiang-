import json
import logging
import jieba
from flask import current_app

logger = logging.getLogger(__name__)


class RelationalRetriever:
    """
    筑语巡匠 - 流程关联/图文导航检索器
    功能：实现从“关键词 -> 图片锚点 -> JSON逻辑块 + 图谱属性”的深度关联检索
    """

    def __init__(self):
        # 1. 获取 ResourceLoader 挂载的内存资源
        self.loader = current_app.resources
        self.image_lookup = self.loader.get_resource('image_lookup')
        self.raw_docs = self.loader.get_resource('raw_docs')

        # 2. 获取 Neo4j 驱动（由 Loader 初始化）
        self.driver = self.loader.get_resource('neo4j_driver')

    def search(self, query, top_k=2):
        """
        模式二主检索入口
        """
        print(f"\n🚀 [DEBUG] [模式二：流程检索] 正在处理提问: '{query}'")

        # 1. 分词与清洗
        keywords = [k for k in jieba.lcut(query) if len(k) > 1]
        print(f"   -> 提取关键词: {keywords}")

        # 2. 匹配图片锚点 (基于名称相似度)
        matched_images = []
        for img_name in self.image_lookup.keys():
            score = sum(1 for k in keywords if k in img_name)
            if score > 0:
                matched_images.append((img_name, score))

        # 按得分降序排序，取前 top_k
        matched_images.sort(key=lambda x: x[1], reverse=True)
        target_images = [item[0] for item in matched_images[:top_k]]

        if not target_images:
            print("   ⚠️  未发现匹配的图片锚点，检索终止。")
            return []

        print(f"   -> 命中图片锚点: {target_images}")

        results = []
        for img_name in target_images:
            # 获取内存索引中预存的信息
            lookup_data = self.image_lookup[img_name]
            full_node = lookup_data.get('full_node', {})
            source_file = lookup_data.get('source', '未知文件')

            # 3. 核心路一：获取 JSON 逻辑块上下文
            # 这里 full_node 就是您之前提到的包含 title, content, level 的整个 dict
            content_text = full_node.get('content', '')
            chapter_title = full_node.get('title', '未命名章节')

            print(f"   -> [路1: JSON定位] 锁定章节: {chapter_title} (来自: {source_file})")

            # 4. 核心路二：图谱联动 (通过 Neo4j 获取属性)
            kg_info = self._query_kg_attributes(img_name)
            print("得到的图谱信息:",kg_info)
            results.append({
                "target_image": img_name,
                "chapter_title": chapter_title,
                "content": content_text,
                "expert_tips": kg_info,
                "source": source_file,
                "hierarchy": lookup_data.get('hierarchy')
            })

        print(f"✅ [DEBUG] 检索完成，组装了 {len(results)} 个工法节点\n")
        return results

    def _query_kg_attributes(self, img_name):
        """
        执行 Cypher 查询，获取图片关联实体的专家提示
        查询路径: (Component)-[:HAS_ILLUSTRATION]->(Image {name: img_name})
                  以及 (Component)-[:USE_EQUIPMENT]->(Equipment)
        """
        if not self.driver:
            print("   [KG] ⚠️ Neo4j 驱动未就绪，跳过图谱检索")
            return []

        # 这里的查询逻辑是：找到这张图关联的构件，并把构件的所有非空属性拿出来，
        # 顺带把构件用的设备也找出来。
        cypher_query = """
        MATCH (comp)-[:HAS_ILLUSTRATION]->(img {name: $img_name})
        OPTIONAL MATCH (comp)-[:USE_EQUIPMENT]->(eq)
        RETURN comp.name as comp_name, 
               comp.properties as comp_props, 
               collect(eq.name) as equipments
        """

        expert_notes = []
        try:
            with self.driver.session() as session:
                result = session.run(cypher_query, img_name=img_name)
                for record in result:
                    comp_name = record["comp_name"]
                    equipments = record["equipments"]

                    # 处理属性
                    props = record["comp_props"]
                    if isinstance(props, str):
                        try:
                            props = json.loads(props)
                        except:
                            props = {}

                    print(f"   -> [路2: 图谱联动] 发现关联构件: {comp_name}")
                    if props is None:
                        props = {}
                    # 组装专家提示文本
                    note = f"【{comp_name} 施工要点】: "
                    tips = [f"{k}: {v}" for k, v in props.items() if k != 'source']
                    note += "；".join(tips)

                    if equipments:
                        note += f" | 推荐设备: {', '.join(equipments)}"

                    expert_notes.append(note)
        except Exception as e:
            print(f"   [KG] ❌ Cypher 执行错误: {e}")

        return expert_notes