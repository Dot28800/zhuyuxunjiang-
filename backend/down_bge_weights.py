import requests
from pathlib import Path
import os
import tarfile  # 新增：解压压缩包


def download_visualized_bge_model():
    """
    下载 官方正确的 中文版本 Visual BGE 模型权重
    适配路径：/root/workspace/zhuyuxunjiang/backend/data/models/bge/
    对应文本模型：bge-small-zh-v1.5
    """
    current_dir = Path(os.path.dirname(os.path.abspath(__file__)))
    model_dir = current_dir / "data" / "models" / "bge"

    # ========== 核心修正：官方正确的文件名和下载地址 ==========
    # 1. 压缩包文件名（官方最新）
    tar_file = model_dir / "bge-visualized-base-zh-v1.5.tar.gz"
    # 2. 解压后的权重文件目录（模型加载时用这个路径）
    extract_dir = model_dir / "bge-visualized-base-zh-v1.5"
    # 3. 官方镜像下载地址（100%可访问）
    download_url = "https://hf-mirror.com/BAAI/bge-visualized/resolve/main/bge-visualized-base-zh-v1.5.tar.gz"

    # 检查是否已解压完成（避免重复下载）
    if extract_dir.exists() and len(list(extract_dir.iterdir())) > 0:
        print(f"✅ 中文模型已解压完成: {extract_dir}")
        return str(extract_dir)

    # 检查压缩包是否已下载
    if not tar_file.exists():
        # 创建目录
        model_dir.mkdir(parents=True, exist_ok=True)
        print(f"📁 创建模型目录: {model_dir}")

        print(f"🚀 开始下载【官方正版】中文视觉模型权重...")
        print(f"   下载地址: {download_url}")

        try:
            response = requests.get(
                download_url,
                stream=True,
                timeout=120,  # 压缩包约1.2GB，延长超时
                headers={"User-Agent": "Mozilla/5.0"}
            )
            response.raise_for_status()

            total_size = int(response.headers.get('content-length', 0))
            downloaded_size = 0

            with open(tar_file, 'wb') as f:
                for chunk in response.iter_content(chunk_size=8192):
                    if chunk:
                        f.write(chunk)
                        downloaded_size += len(chunk)
                        if total_size > 0:
                            progress = (downloaded_size / total_size) * 100
                            print(
                                f"\r📥 下载进度: {progress:.1f}% ({downloaded_size / (1024 * 1024):.1f}/{total_size / (1024 * 1024):.1f} MB)",
                                end='')

            print(f"\n✅ 中文模型压缩包下载完成: {tar_file}")
        except requests.exceptions.RequestException as e:
            print(f"\n❌ 下载失败: {e}")
            if tar_file.exists():
                tar_file.unlink()
            return None
    else:
        print(f"✅ 压缩包已存在，跳过下载")

    # 解压压缩包（关键：官方是tar.gz格式，需要解压）
    print(f"📦 开始解压模型压缩包...")
    try:
        with tarfile.open(tar_file, "r:gz") as tar:
            # 解压到指定目录
            tar.extractall(path=model_dir)
        print(f"✅ 解压完成: {extract_dir}")

        # 可选：删除压缩包节省空间（约1.2GB）
        # tar_file.unlink()
        # print(f"🗑️  删除压缩包，释放空间")

        return str(extract_dir)
    except Exception as e:
        print(f"\n❌ 解压失败: {e}")
        if extract_dir.exists():
            # 递归删除不完整的解压文件
            import shutil
            shutil.rmtree(extract_dir)
        return None


if __name__ == "__main__":
    model_path = download_visualized_bge_model()
    if model_path:
        print(f"\n🎉 中文视觉模型准备就绪！模型路径: {model_path}")
    else:
        print("\n❌ 下载/解压失败，请检查网络或文件地址。")