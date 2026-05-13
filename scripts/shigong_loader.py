import os
import json
import re
from docx import Document
from docx.table import Table
from docx.text.paragraph import Paragraph


def table_to_md(table):
    rows = []
    for row in table.rows:
        cells = [cell.text.strip().replace('\n', ' ') for cell in row.cells]
        if any(cells):
            rows.append("| " + " | ".join(cells) + " |")
    if len(rows) > 1:
        col_count = len(table.columns)
        sep = "| " + " | ".join(["---"] * col_count) + " |"
        rows.insert(1, sep)
    return "\n".join(rows)


def get_level(text):
    """
    针对施工文件的标题识别：
    1级：工厂施工、制作钢筋笼、支模（主要工序名称）
    """
    # 匹配短句且不以标点结尾的行，通常作为施工文件的阶段标题
    if 2 <= len(text) <= 15 and not any(text.endswith(p) for p in ['。', '；', '：', ':', '.']):
        return 1
    return 0


def process_construction_doc(file_path, output_dir, asset_dir):
    # 注意：如果文件是 .doc，请先手动另存为 .docx
    doc = Document(file_path)
    base_name = os.path.basename(file_path).split('.')[0]

    # 提取图片流
    image_dict = {rel.rId: rel.target_part.blob for rel in doc.part.rels.values() if "image" in rel.target_ref}

    root = []
    stack = [{"level": 0, "title": "ROOT", "content": "", "children": []}]
    pending_images = []

    print(f"🏗️ 开始处理现场施工文件: {file_path}")

    for block in doc.element.body:
        if block.tag.endswith('p'):
            p = Paragraph(block, doc)
            text = p.text.strip()

            # 1. 物理提取嵌入图片
            xml_str = p._p.xml
            if 'r:embed' in xml_str:
                rIds = re.findall(r'r:embed="([^"]+)"', xml_str)
                for rid in rIds:
                    if rid in image_dict:
                        pending_images.append(image_dict[rid])

            if not text: continue

            # 2. 识别并拆分图注 (处理并排图注，如 "桁架筋下料机   纵筋下料机")
            # 施工文件图注特点：通常是一行中由多个空格分隔的短词
            if pending_images and not any(text.endswith(p) for p in ['。', '？', '！']):
                # 检查是否是图注行：短语且包含多个空格
                potential_caps = re.split(r'\s{2,}', text)
                if len(potential_caps) >= 1 and len(text) < 40:
                    for cap in potential_caps:
                        if pending_images:
                            img_name = f"现场_{cap.strip()}.png"
                            img_path = os.path.join(asset_dir, img_name)
                            with open(img_path, "wb") as f:
                                f.write(pending_images.pop(0))
                            stack[-1]["content"] += f"\n[[IMAGE:{img_name}]]\n"
                    continue

            # 3. 标题识别与层级管理
            level = get_level(text)
            if level > 0:
                new_node = {
                    "level": level, "title": text, "content": f"## {text}\n",
                    "children": [], "metadata": {"source": base_name}
                }
                while len(stack) > 1 and stack[-1]["level"] >= level:
                    stack.pop()
                stack[-1]["children"].append(new_node)
                stack.append(new_node)
                print(f"   🚩 识别工序: {text}")
            else:
                stack[-1]["content"] += text + "\n"

        elif block.tag.endswith('tbl'):
            table = Table(block, doc)
            stack[-1]["content"] += "\n" + table_to_md(table) + "\n"

    # 结果输出
    output_path = os.path.join(output_dir, f"{base_name}.json")
    with open(output_path, 'w', encoding='utf-8') as f:
        json.dump(stack[0]["children"], f, ensure_ascii=False, indent=2)
    print(f"✅ 施工文件解析完成：{output_path}")


if __name__ == "__main__":
    RAW_DIR = "../data/raw_docs"
    JSON_DIR = "../data/parsed_json"
    ASSET_DIR = "../data/assets/images"

    os.makedirs(JSON_DIR, exist_ok=True)
    os.makedirs(ASSET_DIR, exist_ok=True)

    target_file = os.path.join(RAW_DIR, "现场施工文件.docx")
    if os.path.exists(target_file):
        process_construction_doc(target_file, JSON_DIR, ASSET_DIR)