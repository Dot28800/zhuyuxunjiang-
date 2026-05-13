import os
import json
import re
import fitz  # PyMuPDF
from rapidocr_onnxruntime import RapidOCR


class HainanStandardParser:
    def __init__(self, file_path, asset_dir):
        self.file_path = file_path
        self.asset_dir = asset_dir
        self.base_name = os.path.basename(file_path).split('.')[0]
        self.engine = RapidOCR()
        os.makedirs(asset_dir, exist_ok=True)

    def split_title_lang(self, title_text):
        """拆分中英文标题"""
        match = re.search(r'([a-zA-Z].*)', title_text)
        if match:
            en_part = match.group(1).strip()
            zh_part = title_text[:match.start()].strip()
            return zh_part, en_part
        return title_text, ""

    def clean_ocr_text(self, text):
        """清洗用于层级判定的文本"""
        if not text: return ""
        # 统一标点，移除所有空格进行逻辑判断
        return text.replace(',', '.').replace('，', '.').replace(' ', '')

    def get_level(self, text):
        """匹配海南标准的 1, 2, 3 级标题"""
        t = self.clean_ocr_text(text)
        # 一级：9 装配式结构分项工程
        if re.match(r'^(\d+|附录[A-Z])[\u4e00-\u9fa5]+', t): return 1
        # 二级：9.1 一般规定
        if re.match(r'^\d+\.\d+[\u4e00-\u9fa5]+', t): return 2
        # 三级：9.1.2
        if re.match(r'^\d+\.\d+\.\d+', t): return 3
        return 0

    def parse(self, start_page=12, end_page=None):
        doc = fitz.open(self.file_path)
        if end_page is None:
            end_page = len(doc)

        virtual_root = {"level": 0, "title": "ROOT", "en_title": "", "content": "", "children": []}
        stack = [virtual_root]

        for page_index in range(start_page - 1, end_page):
            print(f"📖 海南标准解析中: 第 {page_index + 1}/{end_page} 页...")
            page = doc[page_index]
            pix = page.get_pixmap(matrix=fitz.Matrix(2, 2))
            img_bytes = pix.tobytes()
            result, _ = self.engine(img_bytes)

            if not result: continue

            # 按垂直位置排序
            lines = sorted(result, key=lambda x: x[0][0][1])

            for line in lines:
                text = line[1].strip()
                # 过滤掉纯页码（海南标准的页码通常在底部中央）
                if text.isdigit() and len(text) < 3: continue
                if not text or len(text) < 2: continue

                # 识别图注并以图注命名保存图片
                if text.startswith("图") and any(k in text for k in ["图", "示意", "构造", "连接", "详图"]):
                    safe_filename = "".join([c for c in text if c.isalnum() or c in (' ', '_', '.', '-')]).strip()
                    img_name = f"HN_{safe_filename}.png"

                    stack[-1]["content"] += f"\n[[IMAGE:{img_name}]]\n"

                    try:
                        box = line[0]
                        # 向上截取：海南标准图片通常在文字上方，向上取 500 像素
                        crop_rect = fitz.Rect(0, max(0, box[0][1] - 500), page.rect.width, box[0][1])
                        pix_crop = page.get_pixmap(clip=crop_rect)
                        pix_crop.save(os.path.join(self.asset_dir, img_name))
                        print(f"   📸 捕获海南标准图示: {img_name}")
                    except:
                        pass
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
    RAW_PDF = "../data/raw_docs/海南省验收标准.pdf"
    ASSET_DIR = "../data/assets/images"
    OUTPUT_JSON = "../data/parsed_json/海南省验收标准.json"

    parser = HainanStandardParser(RAW_PDF, ASSET_DIR)

    # 🚀 建议先从 12 页开始测试 5 页
    tree_data = parser.parse(start_page=12)

    with open(OUTPUT_JSON, 'w', encoding='utf-8') as f:
        json.dump(tree_data, f, ensure_ascii=False, indent=2)

    print(f"\n✅ 海南省标准阶段性解析完成！")