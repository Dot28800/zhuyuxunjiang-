# backend/rag_modules/generation.py
import json
import os
import logging
import base64
from openai import OpenAI

logger = logging.getLogger(__name__)


class MultiModalOpenAIDriver:
    """
    全功能通用驱动：支持流式、历史记忆、多模态图片、深度思考开关
    适用于：Gemini, GLM-5, MiniMax, Kimi, Qwen 等所有 OpenAI 兼容接口
    """

    def __init__(self, model_name, api_key=None, base_url="https://aihubmix.com/v1"):
        self.model_name = model_name
        # 优先使用传入的 key，否则根据 base_url 自动判断环境变量
        if api_key:
            self.api_key = api_key
        elif "dashscope" in base_url:
            self.api_key = os.environ.get('DASHSCOPE_API_KEY')
        else:
            self.api_key = os.environ.get('AIHUBMIX_API_KEY')

        self.base_url = base_url
        self.client = OpenAI(api_key=self.api_key, base_url=self.base_url) if self.api_key else None

    def _encode_image(self, image_path):
        """将本地图片文件转换为 Base64 字符串"""
        try:
            with open(image_path, "rb") as image_file:
                return base64.b64encode(image_file.read()).decode('utf-8')
        except Exception as e:
            logger.error(f"图片编码失败: {e}")
            return None

    def generate_stream(self, prompt, system_prompt="你是一名建筑工程质量验收专家。", history=None, llm_config=None,
                        image_path=None):
        """流式多模态生成接口"""
        if not self.client:
            yield "错误：API Key 未配置，请检查环境变量。"
            return

        # 1. 组装消息列表
        messages = [{"role": "system", "content": system_prompt}]
        if history:
            messages.extend(history)

        # 2. 构造当前用户提问内容 (支持多模态图片)
        user_content = []
        if image_path and os.path.exists(image_path):
            base64_image = self._encode_image(image_path)
            if base64_image:
                user_content.append({
                    "type": "image_url",
                    "image_url": {"url": f"data:image/jpeg;base64,{base64_image}"}
                })

        user_content.append({"type": "text", "text": prompt})
        messages.append({"role": "user", "content": user_content if image_path else prompt})

        # 3. 过滤历史污染（防止之前的报错信息被带入上下文）
        clean_messages = []
        for msg in messages:
            content = msg.get("content", "")
            if isinstance(content, str) and "【API 异常】" in content:
                continue
            clean_messages.append(msg)

        # 4. 组装请求参数
        # 根据模型类型动态调整默认 max_tokens
        default_max_tokens = 4096

        params = {
            "model": self.model_name,
            "messages": clean_messages,
            "stream": True,
            "temperature": llm_config.get('temperature', 0.7) if llm_config else 0.7,
            "max_tokens": llm_config.get('max_tokens', default_max_tokens) if llm_config else default_max_tokens,
        }
        print(f"\n[DEBUG] 发送模型 ID: {self.model_name}")
        print(f"[DEBUG] Base URL: {self.base_url}")
        # 打印最后一条消息的类型，判断是 String 还是 List
        last_msg_type = type(clean_messages[-1]['content'])
        print(f"[DEBUG] 用户消息类型: {last_msg_type}")

        # 5. 动态处理 Thinking 模式
        # 兼容新模型：GLM-5 支持思维链，MiniMax 建议关闭或根据具体文档配置
        '''if llm_config and 'thinking' in llm_config:
            thinking_enabled = llm_config.get('thinking') == 'enabled'
            print("思维链状态:",thinking_enabled)
            # 只有支持 thinking 参数的模型才发送该字段
            if any(k in self.model_name.lower() for k in ["gemini"]):
                params["thinking"] = {"type": "enabled" if thinking_enabled else "disabled"}'''

        print(f"DEBUG: 最终传入参数详情 -> {json.dumps(params, indent=2, ensure_ascii=False)}")

        try:
            response = self.client.chat.completions.create(**params)
            for chunk in response:
                if chunk.choices and chunk.choices[0].delta.content:
                    yield chunk.choices[0].delta.content
        except Exception as e:
            logger.error(f"模型 {self.model_name} 调用异常: {str(e)}")
            yield f"【API 异常】: {str(e)}"


# 保持 GLM47FlashDriver 兼容性
class GLM47FlashDriver(MultiModalOpenAIDriver):
    def __init__(self):
        super().__init__(model_name="glm-4.7-flash-free")


def get_llm_driver(model_name):
    """根据模型名称返回对应的驱动实例"""

    # 1. 阿里云 Qwen 系列
    if "qwen" in model_name.lower():
        return MultiModalOpenAIDriver(
            model_name=model_name,
            base_url="https://dashscope.aliyuncs.com/compatible-mode/v1"
        )

    # 2. AiHubMix 系列模型映射
    model_mapping = {
        "glm-4.7-flash-free": "glm-4.7-flash-free",
        "gemini-3-flash": "gemini-3-flash-preview-free",
        "gpt-4.1-free": "gpt-4.1-free",
        "kimi-coding": "kimi-for-coding-free",
        "coding-glm-5": "coding-glm-5-free",
        "coding-minimax-m2": "coding-minimax-m2-free"
    }

    real_id = model_mapping.get(model_name, model_name)
    return MultiModalOpenAIDriver(model_name=real_id)