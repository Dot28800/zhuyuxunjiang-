import fitz
doc = fitz.open("../data/raw_docs/江苏省验收标准.pdf")
a=10
# 打印第 10 页（通常是正文）的文字
print(f"--- 第10页文字内容 --- \n{doc[11].get_text()}")