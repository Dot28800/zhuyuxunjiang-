import os
import json
import re
import fitz  # PyMuPDF
from rapidocr_onnxruntime import RapidOCR


class JiangsuStandardParser:
    def __init__(self, file_path, asset_dir):
        self.file_path = file_path
        self.asset_dir = asset_dir
        self.base_name = os.path.basename(file_path).split('.')[0]
        self.engine = RapidOCR()
        os.makedirs(asset_dir, exist_ok=True)

    def split_title_lang(self, title_text):
        """中英文标题分离"""
        match = re.search(r'([a-zA-Z].*)', title_text)
        if match:
            en_part = match.group(1).strip()
            zh_part = title_text[:match.start()].strip()
            return zh_part, en_part
        return title_text, ""

    def clean_ocr_text(self, text):
        """清洗层级判定文本"""
        if not text: return ""
        t = text.replace(',', '.').replace('，', '.').replace(' ', '')
        return t

    def get_level(self, text):
        """判定标题层级"""
        t = self.clean_ocr_text(text)
        if re.match(r'^(\d+|附录[A-Z])[\u4e00-\u9fa5]+', t): return 1
        if re.match(r'^\d+\.\d+[\u4e00-\u9fa5]+', t): return 2
        if re.match(r'^\d+\.\d+\.\d+', t): return 3
        return 0

    def parse(self, start_page=8, end_page=None):
        doc = fitz.open(self.file_path)
        if end_page is None:
            end_page = len(doc)

        virtual_root = {"level": 0, "title": "ROOT", "en_title": "", "content": "", "children": []}
        stack = [virtual_root]

        for page_index in range(start_page - 1, end_page):
            print(f"📖 正在 OCR 处理第 {page_index + 1}/{end_page} 页...")
            page = doc[page_index]
            pix = page.get_pixmap(matrix=fitz.Matrix(2, 2))
            img_bytes = pix.tobytes()
            result, _ = self.engine(img_bytes)

            if not result: continue

            # 必须按 y 坐标排序，确保处理完图片后立刻遇到它下方的图注
            lines = sorted(result, key=lambda x: x[0][0][1])

            for line in lines:
                text = line[1].strip()
                if text.isdigit() and len(text) < 4: continue  # 过滤页码
                if not text or len(text) < 2: continue

                # 【核心逻辑修改】：识别图注并根据图注命名图片
                # 江苏标准的图注通常是“图1 XXX”、“图A.0.1 XXX”
                if text.startswith("图") and any(k in text for k in ["示意", "连接", "构造", "节点", "流程"]):
                    # 1. 清洗图注作为合法的保存文件名
                    safe_filename = "".join([c for c in text if c.isalnum() or c in (' ', '_', '.', '-')]).strip()
                    img_name = f"{safe_filename}.png"

                    # 2. 逻辑连接插入 content
                    stack[-1]["content"] += f"\n[[IMAGE:{img_name}]]\n"

                    # 3. 物理截取（由于图注在图下方，我们截取该文字行上方的区域）
                    try:
                        box = line[0]
                        # 向上截取约 450 像素高度的图片区域
                        crop_rect = fitz.Rect(0, max(0, box[0][1] - 450), page.rect.width, box[0][1])
                        pix_crop = page.get_pixmap(clip=crop_rect)

                        save_path = os.path.join(self.asset_dir, img_name)
                        pix_crop.save(save_path)
                        print(f"   📸 已保存图片: {img_name}")
                    except Exception as e:
                        print(f"   ⚠️ 图片截取失败: {text}, 错误: {e}")
                    continue

                level = self.get_level(text)
                if level > 0:
                    zh_title, en_title = self.split_title_lang(text)
                    new_node = {
                        "level": level, "title": zh_title, "en_title": en_title,
                        "content": "", "children": [],
                        "metadata": {"source": self.base_name, "page": page_index + 1}
                    }
                    while len(stack) > 1 and stack[-1]["level"] >= level:
                        stack.pop()
                    stack[-1]["children"].append(new_node)
                    stack.append(new_node)
                    print(f"   ✨ [L{level}] {zh_title}")
                else:
                    stack[-1]["content"] += text + "\n"

        return virtual_root["children"]


if __name__ == "__main__":
    RAW_PDF = "../data/raw_docs/江苏省验收标准.pdf"
    ASSET_DIR = "../data/assets/images"
    OUTPUT_JSON = "../data/parsed_json/江苏省验收标准.json"

    parser = JiangsuStandardParser(RAW_PDF, ASSET_DIR)
    # 建议先测试 10 页看看图片命名效果
    tree_data = parser.parse(start_page=8)

    with open(OUTPUT_JSON, 'w', encoding='utf-8') as f:
        json.dump(tree_data, f, ensure_ascii=False, indent=2)