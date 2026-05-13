import chromadb
import os

# 1. 这里的配置要和你 Config 类里的保持一致
CHROMA_HOST = '127.0.0.1'
CHROMA_PORT = 8001


def check_metadata():
    try:
        # 2. 使用 HttpClient 连接
        client = chromadb.HttpClient(host=CHROMA_HOST, port=CHROMA_PORT)

        # 3. 获取集合
        collection = client.get_collection(name="vision_kb")

        # 4. 获取一条样本数据
        # peek() 会返回前 10 条，我们只看第 1 条
        sample = collection.peek(limit=1)

        if sample['metadatas'] and len(sample['metadatas']) > 0:
            print("🔍 成功连接！当前 vision_kb 中的元数据字段如下：")
            metadata_example = sample['metadatas'][0]
            for key, value in metadata_example.items():
                print(f"   - 【{key}】: {value}")

            # 检查是否有路径字段
            if 'full_path' not in metadata_example:
                print("\n⚠️ 警告：元数据中缺少 'full_path' 字段，重排逻辑(OpenCV)将无法工作。")
        else:
            print("❗ 集合中没有找到数据或没有元数据。")

    except Exception as e:
        print(f"❌ 连接失败: {e}")


if __name__ == "__main__":
    check_metadata()