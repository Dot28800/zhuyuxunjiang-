import os
import json
import http.client
import re
import time

# ================= 配置区 =================
API_KEY = "sk-h4F7Ut5sKoESzj7vB89d8f72FcA442EcA7Ac476c02136007"
API_HOST = "aihubmix.com"
API_PATH = "/v1/chat/completions"

JSON_DIR = "../data/parsed_json"
FINAL_ONTOLOGY_FILE = "../data/name_mappint/global_ontology_mapping.json"

# 扩展后的类别定义，增加更具体的描述
CATEGORIES = """
- Component: 物理构件/实体（如：预制梁、叠合板、套筒、钢筋）。
- Process: 施工动作/工序/方法（如：浇筑、安装方法、饱满度检验、涂刷工艺）。
- Material: 消耗性材料（如：灌浆料、座浆料、密封胶、隔离剂）。
- Equipment: 机械工具（如：起重机、下料机、扫描仪、扭矩扳手）。
- Parameter: 技术参数/指标（如：垂直度偏差、强度等级、允许位移）。
"""

os.environ.pop('HTTP_PROXY', None)
os.environ.pop('HTTPS_PROXY', None)


# ==========================================

def call_glm_api_safe(prompt):
    """底层请求函数，增加了对 latin-1 报错的彻底防护"""
    payload_dict = {
        "model": "kimi-for-coding-free",
        "messages": [{"role": "user", "content": prompt}],
        "temperature": 0.1,  # 降低温度，确保输出严谨
        "thinking": {"type": "enabled"}
    }

    payload = json.dumps(payload_dict, ensure_ascii=False).encode('utf-8')

    headers = {
        "Authorization": f"Bearer {API_KEY}",
        "Content-Type": "application/json; charset=utf-8",
        "Host": API_HOST
    }

    for i in range(3):
        try:
            conn = http.client.HTTPSConnection(API_HOST, timeout=180)
            conn.request("POST", API_PATH, body=payload, headers=headers)
            response = conn.getresponse()
            res_data = response.read().decode('utf-8')
            conn.close()

            res_json = json.loads(res_data)
            content = res_json['choices'][0]['message']['content']

            # 严格提取 JSON 数组
            json_match = re.search(r'\[\s*\{.*\}\s*\]', content, re.DOTALL)
            if json_match:
                return json.loads(json_match.group(0))
            return []
        except Exception as e:
            print(f"   ⚠️ 尝试 {i + 1} 失败: {e}")
            time.sleep(2)
    return []


def clean_title_logic(title):
    """
    预处理：不仅过滤空行，还利用正则剥离文档编号前缀
    例如：'6.3 模块安装' -> '模块安装'
    '1.0.1 构件验收' -> '构件验收'
    """
    if not title: return None
    # 匹配开头的数字、点、空格、特殊符号(●)
    # 规则：匹配 A.1 或 6.3.2 或 10. 等开头的标号
    t = re.sub(r'^[A-Z]?[\d\.\s●]+', '', title).strip()
    if len(t) < 2: return None
    return t


def main():
    # 1. 收集并预处理标题
    all_raw_titles = set()
    files = ["山东省验收标准.json", "江苏省验收标准.json", "海南省验收标准.json", "现场施工文件.json",
             "装配式建筑适用技术应用指南.json"]

    for f_name in files:
        path = os.path.join(JSON_DIR, f_name)
        if os.path.exists(path):
            with open(path, 'r', encoding='utf-8') as f:
                def walk(nodes):
                    for n in nodes:
                        title = n.get('title')
                        cleaned = clean_title_logic(title)
                        if cleaned:
                            all_raw_titles.add(cleaned)
                        if n.get('children'): walk(n['children'])

                walk(json.load(f))

    valid_titles = list(all_raw_titles)
    print(f"📊 原始标题库（去重后）: {len(valid_titles)}")

    # 2. 分批处理
    batch_size = 50  # 减小批次，提高 AI 对每个标题的专注度
    global_mappings = []

    for i in range(0, len(valid_titles), batch_size):
        chunk = valid_titles[i: i + batch_size]
        print(f"⏳ 正在处理第 {i // batch_size + 1} 批次 ({i}/{len(valid_titles)})...")

        prompt = f"""
        作为装配式建筑本体专家，请对以下标题进行“语义保全级”的本体映射。

        类别定义：{CATEGORIES}

        【严格对齐规则】：
        1. 严禁语义降级：如果标题包含“方法”、“工序”、“品种”、“工艺”、“试验”，它代表的是一个【过程】，严禁将其合并到对应的构件中。
           - 错误对齐：[原始: 模板隔离剂涂刷方法] -> [标准名: 模板隔离剂] (丢失了施工逻辑)
           - 正确对齐：[原始: 模板隔离剂涂刷方法] -> [标准名: 模板隔离剂施工工艺] (保留了过程特征)
        2. 严禁不同词性合并：构件（名词）与施工（动词/短语）必须属于不同的标准名。
        3. 归一化仅限于：纠正错别字、统一同义词（如“吊装”与“起吊”）、去除无意义修饰词。
        4. 语义保留：如果标题本身已经很标准（如“预制柱安装”），则标准名保持不变。

        要求输出 JSON 数组格式：
        [
          {{"raw": "原始标题", "std": "归一化后的标准名", "label": "对应类别"}}
        ]

        待处理清单：{json.dumps(chunk, ensure_ascii=False)}
        输出格式示例：
        {{
          "mappings": [
            {{"raw_name": "带有牛腿的预制柱", "standard_name": "预制柱", "label": "Component"}},
            {{"raw_name": "制作钢筋笼", "standard_name": "钢筋加工", "label": "Process"}}
          ]
        }}
        """

        results = call_glm_api_safe(prompt)
        global_mappings.extend(results)
        print(f"   ✅ 已提取 {len(results)} 条严谨映射。")

    # 3. 保存
    final_output = {"mappings": global_mappings}
    os.makedirs(os.path.dirname(FINAL_ONTOLOGY_FILE), exist_ok=True)
    with open(FINAL_ONTOLOGY_FILE, "w", encoding="utf-8") as f:
        json.dump(final_output, f, ensure_ascii=False, indent=2)

    print(f"\n🎉 严谨版本体字典构建完成！文件：{FINAL_ONTOLOGY_FILE}")

if __name__ == "__main__":
    main()