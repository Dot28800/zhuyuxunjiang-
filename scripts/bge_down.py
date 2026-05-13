import os
from huggingface_hub import snapshot_download, hf_hub_download

# --- 配置区 ---
# 1. 纯文本模型 (模式一、二使用)
TEXT_MODEL_NAME = "BAAI/bge-small-zh-v1.5"
TEXT_SAVE_PATH = os.path.join(os.getcwd(), "..","backend","data", "models", "bge-small-zh-v1.5")

# 2. 多模态视觉模型 (模式三使用)
# 视觉模型通常由基础权重 + 视觉微调权重组成
VISUAL_MODEL_REPO = "BAAI/bge-visualized"
VISUAL_FILE_NAME = "Visualized_base_en_v1.5.pth"
VISUAL_SAVE_PATH = os.path.join(os.getcwd(), "..","backend", "data", "models", "bge-visual")


def download_text_model():
    print(f"🚀 正在准备下载纯文本模型: {TEXT_MODEL_NAME}...")
    if not os.path.exists(TEXT_SAVE_PATH):
        os.makedirs(TEXT_SAVE_PATH, exist_ok=True)

    try:
        snapshot_download(
            repo_id=TEXT_MODEL_NAME,
            local_dir=TEXT_SAVE_PATH,
            local_dir_use_symlinks=False,
            endpoint="https://hf-mirror.com"
        )
        print(f"✅ 文本模型已就绪: {TEXT_SAVE_PATH}")
    except Exception as e:
        print(f"❌ 文本模型下载失败: {e}")


def download_visual_model():
    print(f"🚀 正在准备下载多模态视觉权重: {VISUAL_FILE_NAME}...")
    if not os.path.exists(VISUAL_SAVE_PATH):
        os.makedirs(VISUAL_SAVE_PATH, exist_ok=True)

    try:
        # 视觉模型通常只需要下载特定的 .pth 权重文件
        hf_hub_download(
            repo_id=VISUAL_MODEL_REPO,
            filename=VISUAL_FILE_NAME,
            local_dir=VISUAL_SAVE_PATH,
            local_dir_use_symlinks=False,
            endpoint="https://hf-mirror.com"
        )
        print(f"✅ 视觉模型已就绪: {os.path.join(VISUAL_SAVE_PATH, VISUAL_FILE_NAME)}")
    except Exception as e:
        print(f"❌ 视觉模型下载失败: {e}")


if __name__ == "__main__":
    # 执行下载，互不冲突
    #download_text_model()
    print("-" * 30)
    download_visual_model()