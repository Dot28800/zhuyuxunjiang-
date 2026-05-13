import os
import json
import http.client
import re
import time
import csv

# ================= 核心本体与ID配置（维持你的设定） =================
NODE_ID_BASE = {
    "Component": 100000000,
    "Material": 200000000,
    "Equipment": 300000000,
    "Image": 400000000
}

NODE_LABELS = list(NODE_ID_BASE.keys())
REL_TYPES = ["CONSISTS_OF", "USE_MATERIAL", "USE_EQUIPMENT", "HAS_ILLUSTRATION"]

API_KEY = "sk-h4F7Ut5sKoESzj7vB89d8f72FcA442EcA7Ac476c02136007"
API_HOST = "aihubmix.com"
API_PATH = "/v1/chat/completions"

# 动态打包配置
MAX_BATCH_CHARS = 3000

JSON_DIR = "../data/parsed_json"
ONTOLOGY_FILE = "../data/name_mapping/global_ontology_strict_mapping.json"
OUTPUT_NODES = "../data/graph_output/nodes.csv"
OUTPUT_RELS = "../data/graph_output/relationships.csv"
PROGRESS_FILE = "../data/graph_output/processed_progress.json"

os.environ.pop('HTTP_PROXY', None)
os.environ.pop('HTTPS_PROXY', None)


# ===================================================

class ConstructionGraphExtractor:
    def __init__(self):
        # 1. 加载本体映射
        self.name_lookup = {}
        self.label_lookup = {}
        if os.path.exists(ONTOLOGY_FILE):
            with open(ONTOLOGY_FILE, 'r', encoding='utf-8') as f:
                m_list = json.load(f).get("mappings", [])
                self.name_lookup = {m['raw_name']: m['standard_name'] for m in m_list}
                self.label_lookup = {m['raw_name']: m['label'] for m in m_list}

        self.global_id_map = {}
        self.counters = NODE_ID_BASE.copy()

        # 3. 加载断点进度
        self.processed_keys = set()
        if os.path.exists(PROGRESS_FILE):
            with open(PROGRESS_FILE, 'r', encoding='utf-8') as f:
                self.processed_keys = set(json.load(f))

        # 4. 进度统计
        self.total_entries = 0
        self.completed_count = 0
        self.request_count = 0

        os.makedirs(os.path.dirname(OUTPUT_NODES), exist_ok=True)
        self._init_csv_files()

    def _init_csv_files(self):
        if not os.path.exists(OUTPUT_NODES):
            with open(OUTPUT_NODES, 'w', encoding='utf-8-sig', newline='') as f:
                csv.writer(f).writerow(['nodeId', 'label', 'name', 'properties'])
        if not os.path.exists(OUTPUT_RELS):
            with open(OUTPUT_RELS, 'w', encoding='utf-8-sig', newline='') as f:
                csv.writer(f).writerow(['startNodeId', 'endNodeId', 'type', 'properties'])

    def get_consistent_id(self, label, std_name):
        if label not in NODE_ID_BASE:
            label = "Component"
        key = (label, std_name)
        if key not in self.global_id_map:
            self.counters[label] += 1
            self.global_id_map[key] = self.counters[label]
        return self.global_id_map[key]

    def call_glm_api(self, prompt):
        self.request_count += 1
        payload = json.dumps({
            "model": "glm-4.7-flash-free",
            "messages": [{"role": "user", "content": prompt}],
            "temperature": 0.1,
            "thinking": {"type": "enabled"}
        }, ensure_ascii=False).encode('utf-8')
        headers = {"Authorization": f"Bearer {API_KEY}", "Content-Type": "application/json; charset=utf-8",
                   "Host": API_HOST}
        try:
            conn = http.client.HTTPSConnection(API_HOST, timeout=300)
            conn.request("POST", API_PATH, body=payload, headers=headers)
            res = conn.getresponse().read().decode('utf-8')
            conn.close()
            content = json.loads(res)['choices'][0]['message']['content']
            match = re.search(r'(\{.*\})', content, re.DOTALL)
            return json.loads(match.group(1)) if match else None
        except Exception as e:
            print(f"   ⚠️ API 异常: {e}");
            return None

    def extract_and_append_csv(self, batch_data, source):
        """核心提取：将打包好的条文一次性发给 AI"""
        labels_str = ", ".join(NODE_LABELS)
        types_str = ", ".join(REL_TYPES)

        # 构建打包后的内容字符串
        combined_content = ""
        for item in batch_data:
            combined_content += f"\n### 路径: {item['path_titles']}\n内容: {item['content']}\n"

        # 完美恢复并优化你的 Prompt
        prompt = f"""
        你是一位装配式建筑工程专家。请从【技术条文】中提取核心物理实体及其关联属性。

        【待处理内容】：
        {combined_content}
        【来源文件】：{source}

        【严格提取约束】：
        1. 节点类别 (label) 必须且只能从以下枚举中选择：[{labels_str}]。
           - 仅当名词代表核心物理实体（如预制梁、灌浆料）或必要图片时才提取为节点。
        2. 关系类型 (type) 必须且只能从以下枚举中选择：[{types_str}]。必须是基于现有实体之间的关系，不能为了构造关系强行构造不合理的实体。
        3. 实体瘦身（强制属性降级）：
           - 严禁将[数值]、[参数]、[度量单位]提取为独立节点。
           - 严禁将[工序/动词]（如安装、浇筑、验收）提取为独立节点。
           - 上述信息必须全部放入对应物理实体的 "properties" 字段中，作为该实体的属性。properites字段请你结合该实体的上下文提取关键信息构建。
        4. 术语规范：去除标题编号（如 "2.0.1"），保留核心纯粹的术语名。
        5. 严禁幻觉：不能创造文中未出现的关系或实体，不符合枚举要求的实体宁可不提取。
        6. 需要同时关注标题和内容信息，能够结合起来。
        输出格式 (JSON)：
        {{
          "nodes": [ {{"name": "实体名", "label": "枚举值", "properties": {{"数值": "..", "工艺要求": "..", "参数": ".."}}}} ],
          "relations": [ {{"start": "实体名A", "end": "实体名B", "type": "枚举值"}} ]
        }}
        请严格按照文档内容来识别，不能强行创造未出现或者不合理的关系或者节点，已有的部分也应该保持自洽和一致性。
        只有你认为必须识别为实体的名词或少量动词才认为是实体，其余都放到实体的属性里面。提取的实体粒度不要过细。
        """

        raw_result = self.call_glm_api(prompt)
        if not raw_result: return

        local_name_map = {}
        with open(OUTPUT_NODES, 'a', encoding='utf-8-sig', newline='') as f:
            writer = csv.writer(f)
            for n in raw_result.get("nodes", []):
                raw_name = n['name']
                clean_name = re.sub(r'^[A-Z]?[\d\.\s●]+', '', raw_name).strip()
                std_name = self.name_lookup.get(clean_name, clean_name)
                label = n.get('label', 'Component')
                node_id = self.get_consistent_id(label, std_name)
                local_name_map[raw_name] = node_id
                props = {**n.get("properties", {}), "source": source}
                writer.writerow([node_id, label, std_name, json.dumps(props, ensure_ascii=False)])

        with open(OUTPUT_RELS, 'a', encoding='utf-8-sig', newline='') as f:
            writer = csv.writer(f)
            for r in raw_result.get("relations", []):
                s_id = local_name_map.get(r['start'])
                e_id = local_name_map.get(r['end'])
                if s_id and e_id:
                    writer.writerow([s_id, e_id, r['type'], json.dumps({"source": source}, ensure_ascii=False)])

        # 批量保存进度
        for item in batch_data:
            key = f"{source}||{item['node_title']}"
            self.processed_keys.add(key)
            self.completed_count += 1

        with open(PROGRESS_FILE, 'w', encoding='utf-8') as pf:
            json.dump(list(self.processed_keys), pf, ensure_ascii=False)

        # 实时进度反馈
        percent = (self.completed_count / self.total_entries) * 100 if self.total_entries > 0 else 0
        print(f"   📊 进度: {percent:.2f}% ({self.completed_count}/{self.total_entries}) | 请求数: {self.request_count}")

    def get_block_content(self, node, path=""):
        """递归收集块内容：修正标题信息损失"""
        current_title = node.get('title', '').strip()
        current_path = f"{path} > {current_title}"
        items = []
        content = node.get("content", "").strip()

        # 信息补偿：即使 content 为空，如果标题够长且包含关键词，也作为信息源提取
        has_info = len(content) > 5 or (
                    len(current_title) > 10 and any(kw in current_title for kw in ["应", "不应", "须", "规定","需要"]))

        if has_info:
            items.append({
                "path_titles": current_path,
                "content": content if content else "[关键信息包含在标题中]",
                "node_title": current_title
            })

        if "children" in node:
            for child in node["children"]:
                items.extend(self.get_block_content(child, current_path))
        return items

    def run(self):
        target_files = ["山东省验收标准.json", "江苏省验收标准.json", "海南省验收标准.json", "现场施工文件.json",
                        "装配式建筑适用技术应用指南.json"]

        # 1. 预扫描统计
        print("🔍 预扫描任务总量中...")
        all_data = {}
        for f_name in target_files:
            p = os.path.join(JSON_DIR, f_name)
            if os.path.exists(p):
                with open(p, 'r', encoding='utf-8') as f:
                    data = json.load(f)
                    all_data[f_name] = data
                    for block in data:
                        self.total_entries += len(self.get_block_content(block))

        print(f"📈 预处理完成。总条目数: {self.total_entries}，开始提取...")

        # 2. 迭代处理
        for f_name, blocks in all_data.items():
            print(f"\n🚀 处理文档: {f_name}")
            current_batch = []
            current_batch_len = 0

            for block in blocks:
                # 检查此一级标题下的整体进度
                if f"{f_name}||{block['title']}" in self.processed_keys:
                    # 注意：简单跳过已标记的 node_title
                    continue

                items = self.get_block_content(block)
                if not items: continue

                block_len = sum(len(it['content']) for it in items)

                # 动态打包逻辑
                if current_batch and (current_batch_len + block_len > MAX_BATCH_CHARS):
                    self.extract_and_append_csv(current_batch, f_name)
                    current_batch, current_batch_len = [], 0

                current_batch.extend(items)
                current_batch_len += block_len

                if current_batch_len > MAX_BATCH_CHARS:
                    self.extract_and_append_csv(current_batch, f_name)
                    current_batch, current_batch_len = [], 0

            if current_batch:
                self.extract_and_append_csv(current_batch, f_name)

        print(f"\n🎉 提取大功告成！请求总数: {self.request_count}")


if __name__ == "__main__":
    ConstructionGraphExtractor().run()