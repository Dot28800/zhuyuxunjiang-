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


def split_title_lang(title_text):
    """
    将标题拆分为中文和英文两部分。
    针对格式: "2.0.7 钢筋连接用套筒灌浆料    grout for..."
    """
    # 匹配规则：找到第一个连续的英文字母起始点（考虑常见的连字符和空格）
    # 我们认为包含 a-z 的部分为英文标题
    match = re.search(r'([a-zA-Z].*)', title_text)
    if match:
        en_part = match.group(1).strip()
        zh_part = title_text[:match.start()].strip()
        return zh_part, en_part
    return title_text, ""


def get_standard_level(text):
    raw_text = text.replace('●', '.').strip()

    # 三级标题：如 "2. 0. 7" 或 "7.2.1"
    match3 = re.match(r'^(\d+\s*\.\s*\d+\s*\.\s*\d+)\s*(.*)', raw_text)
    if match3:
        clean_id = match3.group(1).replace(' ', '')
        zh_title, en_title = split_title_lang(match3.group(2))
        return 3, f"{clean_id} {zh_title}", en_title

    # 二级标题：如 "6. 2"
    match2 = re.match(r'^(\d+\s*\.\s*\d+)\s*(.*)', raw_text)
    if match2:
        clean_id = match2.group(1).replace(' ', '')
        zh_title, en_title = split_title_lang(match2.group(2))
        return 2, f"{clean_id} {zh_title}", en_title

    # 一级标题：如 "1  总 则"
    match1 = re.match(r'^(\d+)\s+([\u4e00-\u9fa5\s]+)$', raw_text)
    if match1:
        clean_name = re.sub(r'\s+', '', match1.group(2))
        return 1, f"{match1.group(1)} {clean_name}", ""

    # 附录处理
    if re.match(r'^附录\s*[A-Z]', raw_text):
        return 1, raw_text, ""

    return 0, text, ""


def process_standard_docx(file_path, output_dir):
    doc = Document(file_path)
    base_name = os.path.basename(file_path).split('.')[0]

    # 初始虚拟根节点
    default_node = {"level": 0, "title": "ROOT", "en_title": "", "content": "", "children": []}
    stack = [default_node]

    print(f"🔍 开始解析并优化数据结构: {file_path}")

    for block in doc.element.body:
        if block.tag.endswith('p'):
            p = Paragraph(block, doc)
            text = p.text.strip()
            if not text: continue

            level, zh_title, en_title = get_standard_level(text)

            if level > 0:
                print(f"找到标题 [L{level}]: {zh_title} | 英文: {en_title}")

                new_node = {
                    "level": level,
                    "title": zh_title,
                    "en_title": en_title,
                    "content": "",  # content 初始为空，不再包含标题前缀
                    "children": [],
                    "metadata": {"source": base_name}
                }

                while len(stack) > 1 and stack[-1]["level"] >= level:
                    stack.pop()

                stack[-1]["children"].append(new_node)
                stack.append(new_node)
            else:
                if stack:
                    stack[-1]["content"] += text + "\n"

        elif block.tag.endswith('tbl'):
            table = Table(block, doc)
            if stack:
                stack[-1]["content"] += "\n" + table_to_md(table) + "\n"

    final_data = default_node["children"]
    output_path = os.path.join(output_dir, f"{base_name}.json")
    with open(output_path, 'w', encoding='utf-8') as f:
        json.dump(final_data, f, ensure_ascii=False, indent=2)

    print(f"\n✅ 优化解析完成！精简版结构保存至: {output_path}")


if __name__ == "__main__":
    OUTPUT_FOLDER = "../data/parsed_json"
    os.makedirs(OUTPUT_FOLDER, exist_ok=True)

    input_file = "../data/raw_docs/山东省验收标准.docx"
    if os.path.exists(input_file):
        process_standard_docx(input_file, OUTPUT_FOLDER)