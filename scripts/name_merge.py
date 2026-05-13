import json
import http.client
import os
import re

# ================= 配置区 =================
API_KEY = "你的_AIHUBMIX_API_KEY"
API_HOST = "aihubmix.com"
API_PATH = "/v1/chat/completions"

INPUT_FILE = "../data/name_mappint/global_ontology_mapping.json"  # 你现在正在生成的那个文件
FINAL_FILE = "../data/name_mappint/global_ontology_dictionary.json"  # 最终的本体字典

# 扩充后的 5 个类别
CATEGORIES = """
- Component: 物理构件（如：预制梁、叠合板、套筒、钢筋）。
- Process: 施工/验收动作（如：浇筑、安装、检验、吊装）。
- Material: 消耗性材料（如：灌浆料、座浆料、密封胶）。
- Equipment: 机械工具（如：起重机、下料机、扭矩扳手）。
- Parameter: 技术参数/指标（如：垂直度、偏差值、强度等级）。
"""

os.environ.pop('HTTP_PROXY', None)
os.environ.pop('HTTPS_PROXY', None)


# ==========================================

def call_glm_api(prompt):
    payload = json.dumps({
        "model": "glm-4.7-flash-free",
        "messages": [{"role": "user", "content": prompt}],
        "temperature": 0.2
    }, ensure_ascii=False).encode('utf-8')

    headers = {
        "Authorization": f"Bearer {API_KEY}",
        "Content-Type": "application/json; charset=utf-8",
        "Host": API_HOST
    }

    conn = http.client.HTTPSConnection(API_HOST, timeout=120)
    conn.request("POST", API_PATH, body=payload, headers=headers)
    res = conn.getresponse().read().decode('utf-8')
    conn.close()

    # 提取 JSON 数组
    match = re.search(r'\[.*\]', res, re.DOTALL)
    return json.loads(match.group(0)) if match else []


def main():
    if not os.path.exists(INPUT_FILE):
        print(f"❌ 找不到输入文件 {INPUT_FILE}，请等之前的脚本跑完。")
        return

    # 1. 读取第一步跑出的结果
    with open(INPUT_FILE, 'r', encoding='utf-8') as f:
        draft_data = json.load(f)["mappings"]

    # 2. 提取所有不重复的 standard_name
    candidate_stds = list(set([m['standard_name'] for m in draft_data]))
    print(f"📊 第一步产出了 {len(candidate_stds)} 个候选标准名。开始全局对齐...")

    # 3. 让 AI 进行全局合并与多类别重分类
    prompt = f"""
    作为建筑工程本体专家，请对以下【候选标准名】进行全局合并和类别对齐。

    类别定义：{CATEGORIES}

    要求：
    1. 合并同义词：例如将“预制混凝土柱”合并到“预制柱”。
    2. 重新分类：根据 5 个新类别准确标记。
    3. 输出 JSON 数组格式：
    [
      {{"candidate": "候选名", "final_std": "最终唯一名", "label": "新类别"}}
    ]

    待处理名单：{json.dumps(candidate_stds, ensure_ascii=False)}
    """

    alignment_results = call_glm_api(prompt)

    # 建立对齐查找表 (Candidate -> Final)
    # 也要建立 Final -> Label 的查找表
    align_map = {item['candidate']: item['final_std'] for item in alignment_results}
    label_map = {item['final_std']: item['label'] for item in alignment_results}

    # 4. 生成最终的 900 条全量映射表
    final_mappings = []
    for item in draft_data:
        raw = item['raw_name']
        old_std = item['standard_name']

        # 通过二次对齐找到“真身”
        final_std = align_map.get(old_std, old_std)
        final_label = label_map.get(final_std, item['label'])  # 优先用新类别，没找到用旧的

        final_mappings.append({
            "raw_name": raw,
            "standard_name": final_std,
            "label": final_label
        })

    # 5. 保存结果
    with open(FINAL_FILE, "w", encoding="utf-8") as f:
        json.dump({"mappings": final_mappings}, f, ensure_ascii=False, indent=2)

    print(f"🎉 全局字典已生成！共 {len(final_mappings)} 条映射，文件：{FINAL_FILE}")


if __name__ == "__main__":
    main()