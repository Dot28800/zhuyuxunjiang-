import os
import json
import re
from docx import Document
from docx.table import Table
from docx.text.paragraph import Paragraph


def table_to_md(table):
    """将Word表格转为Markdown"""
    rows = []
    for row in table.rows:
        rows.append("| " + " | ".join(cell.text.strip().replace('\n', ' ') for cell in row.cells) + " |")
    if len(rows) > 1:
        sep = "| " + " | ".join(["---"] * len(table.columns)) + " |"
        rows.insert(1, sep)
    return "\n".join(rows)


def get_level(text):
    """
    根据正则判断标题层级数值：
    1: 顶级 (如: 3 原理与特点)
    2: 二级 (如: 3.1 结构体系概念)
    3: 三级 (如: 1）标准化设计)
    0: 普通正文
    """
    if re.match(r'^\d+\s+.+', text): return 1
    if re.match(r'^\d+\.\d+\s+.+', text): return 2
    if re.match(r'^\d+[\)）].+', text): return 3
    return 0


def process_docx(file_path, output_dir, asset_dir):
    doc = Document(file_path)
    base_name = os.path.basename(file_path).split('.')[0]

    # 建立图片二进制映射
    image_dict = {rel.rId: rel.target_part.blob for rel in doc.part.rels.values() if "image" in rel.target_ref}

    # 树形结构根部
    root = []
    stack = []  # 用于追踪当前父节点的栈
    pending_images = []  # 待命名的图片二进制队列

    # 初始化一个虚拟的“未分类”根块，防止文档开头没有标题
    default_node = {"level": 0, "title": "前言/概述", "content": "", "children": [], "metadata": {"source": base_name}}
    root.append(default_node)
    stack.append(default_node)

    for block in doc.element.body:
        if block.tag.endswith('p'):
            p = Paragraph(block, doc)
            text = p.text.strip()

            # 1. 物理提取图片 (检查段落中的嵌入图片)
            xml_str = p._p.xml
            if 'r:embed' in xml_str:
                rIds = re.findall(r'r:embed="([^"]+)"', xml_str)
                for rid in rIds:
                    if rid in image_dict:
                        pending_images.append(image_dict[rid])

            if not text: continue

            # 2. 识别并拆分图注 (处理一行多图多注)
            if text.startswith("图") and pending_images:
                # 识别多个空格分割的图注，如 "图21 XXX    图22 YYY"
                captions = re.split(r'\s{2,}', text)
                for cap in captions:
                    if cap.startswith("图") and pending_images:
                        safe_cap = "".join([c for c in cap if c.isalnum() or c in (' ', '_')]).strip()
                        img_name = f"{safe_cap}.png"
                        img_path = os.path.join(asset_dir, img_name)
                        with open(img_path, "wb") as f:
                            f.write(pending_images.pop(0))
                        # 将占位符追加到当前活跃节点的 content 中
                        stack[-1]["content"] += f"\n[[IMAGE:{img_name}]]\n"
                continue

            # 3. 层次结构管理 (基于正则识别标题)
            level = get_level(text)
            if level > 0:
                new_node = {
                    "level": level,
                    "title": text,
                    "content": f"{'#' * (level + 1)} {text}\n",  # Markdown 格式化
                    "children": [],
                    "metadata": {"source": base_name}
                }

                # 栈管理：弹出所有同级或更深层级的节点，找到当前节点的父亲
                while stack and stack[-1]["level"] >= level and stack[-1]["level"] != 0:
                    stack.pop()

                # 将新节点加入父亲的 children 列表
                if stack:
                    stack[-1]["children"].append(new_node)
                else:
                    root.append(new_node)

                stack.append(new_node)  # 自己成为新的活跃节点
            else:
                # 普通正文，追加到当前栈顶节点的 content
                stack[-1]["content"] += text + "\n"

        elif block.tag.endswith('tbl'):
            table = Table(block, doc)
            if stack:
                stack[-1]["content"] += "\n" + table_to_md(table) + "\n"

    # 兜底：处理没被命名的图片
    for i, img_data in enumerate(pending_images):
        img_name = f"{base_name}_unnamed_{i}.png"
        with open(os.path.join(asset_dir, img_name), "wb") as f:
            f.write(img_data)

    # 过滤掉空的初始节点
    final_root = [n for n in root if n["content"].strip() or n["children"]]

    # 输出 JSON
    output_path = os.path.join(output_dir, f"{base_name}.json")
    with open(output_path, 'w', encoding='utf-8') as f:
        json.dump(final_root, f, ensure_ascii=False, indent=2)
    print(f"✅ {base_name} 树状解析完成，产出：{output_path}")


if __name__ == "__main__":
    RAW_DIR = "../data/raw_docs"
    JSON_DIR = "../data/parsed_json"
    ASSET_DIR = "../data/assets/images"

    os.makedirs(JSON_DIR, exist_ok=True)
    os.makedirs(ASSET_DIR, exist_ok=True)

    target_file = os.path.join(RAW_DIR, "装配式建筑适用技术应用指南.docx")
    if os.path.exists(target_file):
        process_docx(target_file, JSON_DIR, ASSET_DIR)