import pandas as pd
import json
from neo4j import GraphDatabase
import logging

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)


class ConstructionImporter:
    def __init__(self, uri, user, password):
        self.driver = GraphDatabase.driver(uri, auth=(user, password))

    def close(self):
        self.driver.close()

    def _flatten_props(self, props):
        """核心修复逻辑：将嵌套的字典/列表转化为字符串"""
        clean_props = {}
        if not isinstance(props, dict):
            return clean_props

        for k, v in props.items():
            # 如果值是字典或列表，Neo4j 不支持直接存为属性，需序列化为字符串
            if isinstance(v, (dict, list)):
                clean_props[k] = json.dumps(v, ensure_ascii=False)
            else:
                clean_props[k] = v
        return clean_props

    def import_data(self, nodes_csv, rels_csv):
        with self.driver.session() as session:
            logger.info("正在清理 Neo4j 中的旧数据...")
            session.run("MATCH (n:Concept) DETACH DELETE n")

            logger.info("创建 nodeId 唯一性约束...")
            session.run("CREATE CONSTRAINT IF NOT EXISTS FOR (n:Concept) REQUIRE n.nodeId IS UNIQUE")

            # 导入节点
            logger.info(f"正在从 {nodes_csv} 导入节点...")
            nodes_df = pd.read_csv(nodes_csv)
            for _, row in nodes_df.iterrows():
                try:
                    raw_props = json.loads(row['properties'])
                except:
                    raw_props = {}

                # 【执行扁平化转换】
                props = self._flatten_props(raw_props)

                cypher_nodes = """
                MERGE (n:Concept {nodeId: $node_id})
                ON CREATE SET n.name = $name, n.label = $label, n += $props
                WITH n
                CALL apoc.create.addLabels(n, [$label]) YIELD node
                RETURN node
                """
                session.run(cypher_nodes,
                            node_id=int(row['nodeId']),
                            name=str(row['name']),
                            label=str(row['label']),
                            props=props)

            # 导入关系
            logger.info(f"正在从 {rels_csv} 导入关系...")
            rels_df = pd.read_csv(rels_csv)
            for _, row in rels_df.iterrows():
                try:
                    raw_rel_props = json.loads(row['properties'])
                except:
                    raw_rel_props = {}

                # 关系属性同样需要扁平化
                rel_props = self._flatten_props(raw_rel_props)
                rel_type = str(row['type'])

                cypher_rels = f"""
                MATCH (start:Concept {{nodeId: $start_id}})
                MATCH (end:Concept {{nodeId: $end_id}})
                MERGE (start)-[r:`{rel_type}`]->(end)
                SET r += $props
                """
                session.run(cypher_rels,
                            start_id=int(row['startNodeId']),
                            end_id=int(row['endNodeId']),
                            props=rel_props)

        logger.info("🎉 装配式建筑知识图谱导入完成！")


if __name__ == "__main__":
    # 使用 127.0.0.1 避开 IPv6 解析干扰
    URI = "bolt://127.0.0.1:7688"
    USER = "neo4j"
    PWD = "zhuyuxunjiang"

    nodes_path = "../data/graph_output/nodes.csv"
    rels_path = "../data/graph_output/relationships.csv"

    importer = ConstructionImporter(URI, USER, PWD)
    try:
        importer.import_data(nodes_path, rels_path)
    except Exception as e:
        logger.error(f"导入失败: {e}")
    finally:
        importer.close()