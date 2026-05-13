import os
import json
import http.client
import re
import time
import csv
import pandas as pd

# ================= 配置区 =================
API_KEY = "sk-h4F7Ut5sKoESzj7vB89d8f72FcA442EcA7Ac476c02136007"
API_HOST = "aihubmix.com"
API_PATH = "/v1/chat/completions"

# 节点类别白名单
NODE_LABELS = ["Component", "Material", "Equipment", "Image"]

# 输入输出路径
INPUT_NODES = "../data/graph_output/nodes.csv"
INPUT_RELS = "../data/graph_output/relationships.csv"
OUTPUT_NODES = "../data/graph_output/nodes_refined.csv"
OUTPUT_RELS = "../data/graph_output/relationships_refined.csv"

BATCH_SIZE = 60  # 每批发送给 AI 进行审计的节点数


# ==========================================

class GraphRefiner:
    def __init__(self):
        self.nodes_df = pd.read_csv(INPUT_NODES)
        self.rels_df = pd.read_csv(INPUT_RELS)
        self.merge_map = {}  # 旧ID -> 新ID
        self.label_map = {}  # nodeId -> 新label
        self.delete_list = set()  # 待删除的非法节点ID

    def call_glm_api(self, prompt):
        payload = json.dumps({
            "model": "glm-4.7-flash-free",
            "messages": [{"role": "user", "content": prompt}],
            "temperature": 0.1,
            "thinking": {"type": "enabled"}
        }, ensure_ascii=False).encode('utf-8')
        headers = {"Authorization": f"Bearer {API_KEY}", "Content-Type": "application/json; charset=utf-8",
                   "Host": API_HOST}

        for i in range(3):
            try:
                conn = http.client.HTTPSConnection(API_HOST, timeout=300)
                conn.request("POST", API_PATH, body=payload, headers=headers)
                res = conn.getresponse().read().decode('utf-8')
                conn.close()
                content = json.loads(res)['choices'][0]['message']['content']
                match = re.search(r'(\{.*\})', content, re.DOTALL)
                return json.loads(match.group(1)) if match else None
            except Exception as e:
                print(f"   ⚠️ API 审计异常: {e}");
                time.sleep(5)
        return None

    def audit_batch(self, batch_df):
        """让 AI 审计这一批节点并返回合并建议"""
        nodes_info = ""
        for _, row in batch_df.iterrows():
            nodes_info += f"ID:{row['nodeId']}, Name:{row['name']}, Label:{row['label']}, Props:{row['properties']}\n"

        prompt = f"""
        你是一位知识图谱专家。请对以下装配式建筑节点列表进行【语义审计】。

        【审计任务】：
        1. 识别同义词：找出名称不同但指代同一实体的节点（如“预制柱”和“预制混凝土柱”），合并它们。
        2. 识别非法节点：如果节点是纯数值（如“5mm”）、纯动词（如“安装”）、或无意义标题，请将其标记为删除。
        3. 纠正类别：Label 必须在 [{NODE_LABELS}] 中。如果不合理请纠正。

        【待审计节点列表】：
        {nodes_info}

        【输出格式 (严格 JSON)】：
        {{
          "merges": [ {{"old_id": 123, "new_id": 456, "reason": "同义词"}} ],
          "deletes": [ {{"id": 789, "reason": "属性/数值节点"}} ],
          "label_fixes": [ {{"id": 101, "new_label": "Component"}} ]
        }}
        """
        return self.call_glm_api(prompt)

    def apply_refinement(self):
        print("\n🛠️ 正在执行同步改良逻辑...")

        # 1. 修正 Label
        for nid, new_lb in self.label_map.items():
            self.nodes_df.loc[self.nodes_df['nodeId'] == int(nid), 'label'] = new_lb

        # 2. 同步更新关系表（核心：保障自洽）
        # 将关系的起点和终点 ID 根据合并映射表进行替换
        self.rels_df['startNodeId'] = self.rels_df['startNodeId'].replace(self.merge_map)
        self.rels_df['endNodeId'] = self.rels_df['endNodeId'].replace(self.merge_map)

        # 3. 移除被删除节点的关联关系
        self.rels_df = self.rels_df[~self.rels_df['startNodeId'].isin(self.delete_list)]
        self.rels_df = self.rels_df[~self.rels_df['endNodeId'].isin(self.delete_list)]

        # 4. 移除自环关系（合并后可能产生的 A->A 关系）
        self.rels_df = self.rels_df[self.rels_df['startNodeId'] != self.rels_df['endNodeId']]

        # 5. 清理节点表
        # 删除被合并的旧 ID 和 标记删除的 ID
        nodes_to_drop = list(self.merge_map.keys()) + list(self.delete_list)
        self.nodes_df = self.nodes_df[~self.nodes_df['nodeId'].isin(nodes_to_drop)]

        # 6. 关系表去重（合并可能产生多条同样的边）
        self.rels_df.drop_duplicates(inplace=True)

    def run(self):
        print(f"🔍 开始审计全量节点，共 {len(self.nodes_df)} 个...")

        # 按照 BATCH_SIZE 进行分批审计
        for i in range(0, len(self.nodes_df), BATCH_SIZE):
            chunk = self.nodes_df.iloc[i: i + BATCH_SIZE]
            print(f"   ⏳ 审计批次 {i // BATCH_SIZE + 1}...")

            result = self.audit_batch(chunk)
            if result:
                # 记录合并映射
                for m in result.get("merges", []):
                    self.merge_map[int(m['old_id'])] = int(m['new_id'])
                # 记录删除名单
                for d in result.get("deletes", []):
                    self.delete_list.add(int(d['id']))
                # 记录Label修正
                for l in result.get("label_fixes", []):
                    self.label_map[int(l['id'])] = l['new_label']

        # 执行全局同步
        self.apply_refinement()

        # 保存结果
        self.nodes_df.to_csv(OUTPUT_NODES, index=False, encoding='utf-8-sig')
        self.rels_df.to_csv(OUTPUT_RELS, index=False, encoding='utf-8-sig')
        print(f"\n🎉 改良完成！生成：\n - {OUTPUT_NODES}\n - {OUTPUT_RELS}")


if __name__ == "__main__":
    refiner = GraphRefiner()
    refiner.run()