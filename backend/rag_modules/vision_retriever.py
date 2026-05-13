import logging
import torch
import cv2  # 需要安装 opencv-python
import numpy as np
from flask import current_app

logger = logging.getLogger(__name__)


class VisionRetriever:
    def __init__(self):
        self.loader = current_app.resources
        self.visual_encoder = self.loader.get_resource('visual_encoder')
        self.chroma_client = self.loader.get_resource('chroma_client')

        try:
            self.collection = self.chroma_client.get_collection(name="vision_kb")
        except Exception as e:
            logger.error(f"❌ 无法获取图片向量集合: {e}")
            self.collection = None

    def _get_visual_feature(self, image_path):
        """
        提取低级视觉特征（以颜色直方图为例，代表整体视觉感官）
        """
        img = cv2.imread(image_path)
        if img is None: return None
        # 转换为 HSV 空间，对光照更鲁棒
        hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
        # 计算直方图并归一化
        hist = cv2.calcHist([hsv], [0, 1], None, [180, 256], [0, 180, 0, 256])
        cv2.normalize(hist, hist, 0, 1, cv2.NORM_MINMAX)
        return hist

    def search(self, query_image_path, top_k=1, score_threshold=0.8, visual_weight=0.2):
        """
        :param visual_weight: 整体视觉信息的权重 (0.0 ~ 1.0)
        """
        if not self.collection or not self.visual_encoder:
            return []

        # 1. 语义特征检索 (获取比 top_k 更多的候选者用于重排)
        with torch.no_grad():
            query_vector = self.visual_encoder.encode(image=query_image_path)
            embedding = query_vector.tolist()[0]

        # 粗筛取 5-10 个候选
        search_limit = max(top_k * 3, 5)
        results = self.collection.query(
            query_embeddings=[embedding],
            n_results=search_limit,
            include=["metadatas", "distances"]
        )

        # 2. 准备查询图的视觉特征
        query_visual = self._get_visual_feature(query_image_path)

        final_candidates = []
        if results['ids'] and len(results['ids'][0]) > 0:
            for i in range(len(results['ids'][0])):
                semantic_dist = results['distances'][0][i]  # 越小越像
                metadata = results['metadatas'][0][i]
                # 假设 metadata 里存了图片的绝对路径 'full_path'
                cand_path = metadata.get('path')

                # 计算视觉相似度得分
                visual_score = 0.5  # 默认值
                if query_visual is not None and cand_path:
                    cand_visual = self._get_visual_feature(cand_path)
                    if cand_visual is not None:
                        # 使用巴氏距离计算直方图相似度 (0完全相同, 1完全不同)
                        visual_dist = cv2.compareHist(query_visual, cand_visual, cv2.HISTCMP_BHATTACHARYYA)
                        visual_score = visual_dist

                # 3. 加权融合得分 (综合距离，越小越像)
                # semantic_dist 通常在 0~1 之间，visual_score 也在 0~1 之间
                combined_score = (1 - visual_weight) * semantic_dist + visual_weight * visual_score

                if combined_score <= score_threshold:
                    final_candidates.append({
                        "image_name": results['ids'][0][i],
                        "score": combined_score,
                        "semantic_dist": semantic_dist,
                        "visual_dist": visual_score,
                        "metadata": metadata
                    })

        # 按最终得分排序并截取 top_k
        final_candidates.sort(key=lambda x: x['score'])
        return final_candidates[:top_k]