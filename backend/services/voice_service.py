# backend/services/voice_service.py
import concurrent.futures
import json
import time
import logging
import threading
from flask import current_app

# 1. 导入你刚安装成功的 NLS SDK
import nls

# 2. 导入核心 SDK 用于获取 Token
from aliyunsdkcore.client import AcsClient
from aliyunsdkcore.request import CommonRequest

from rag_modules.generation import get_llm_driver

logger = logging.getLogger(__name__)


class AliyunVoiceService:
    def __init__(self):
        self._token = None
        self._expire_time = 0
        self.result_text = None

    def _get_token(self):
        """使用 CommonRequest 获取 Token，解决 404 问题"""
        now = int(time.time())
        if self._token and self._expire_time - now > 600:
            return self._token

        ak_id = current_app.config['ALIYUN_ACCESS_KEY_ID']
        ak_secret = current_app.config['ALIYUN_ACCESS_KEY_SECRET']

        # 使用核心 SDK 客户端
        client = AcsClient(ak_id, ak_secret, "cn-shanghai")
        request = CommonRequest()
        request.set_method('POST')
        request.set_domain("nls-meta.cn-shanghai.aliyuncs.com")
        request.set_version("2019-02-28")
        request.set_action_name('CreateToken')

        try:
            response = client.do_action_with_exception(request)
            jss = json.loads(response.decode("utf-8"))
            if 'Token' in jss:
                self._token = jss['Token']['Id']
                self._expire_time = int(jss['Token']['ExpireTime'])
                logger.info("✅ 成功通过 SDK 获取新 Token")
                return self._token
        except Exception as e:
            logger.error(f"❌ Token 获取失败: {e}")
            return None

    # --- NLS SDK 回调函数 ---
    def _on_completed(self, message, *args):
        """当识别完成时触发"""
        try:
            data = json.loads(message)
            # 提取 payload 中的最终结果
            self.result_text = data.get("payload", {}).get("result", "")
            logger.info(f"🎤 NLS SDK 识别结果: {self.result_text}")
        except Exception as e:
            logger.error(f"解析结果失败: {e}")

    def recognize_speech(self, audio_data):
        """核心：使用官方 NLS SDK (WebSocket) 进行识别"""
        token = self._get_token()
        if not token:
            return None

        self.result_text = None  # 重置
        app_key = current_app.config['ALIYUN_VOICE_APP_KEY']

        # 初始化识别器
        # URL 参照图片中的外网地址
        sr = nls.NlsSpeechRecognizer(
            url="wss://nls-gateway-cn-shanghai.aliyuncs.com/ws/v1",
            token=token,
            appkey=app_key,
            on_completed=self._on_completed
        )

        try:
            # 启动识别：Flutter 传的是 aac/m4a，但 SDK 的 aformat="pcm" 通常能兼容流式字节
            # 如果识别效果不好，建议在 Flutter 端录制为 pcm
            sr.start(aformat="pcm", sample_rate=16000, ch=1)

            # 模拟流式发送：SDK 要求分片发送
            # 这里的 audio_data 是前端传来的完整二进制流
            chunk_size = 640
            for i in range(0, len(audio_data), chunk_size):
                chunk = audio_data[i: i + chunk_size]
                sr.send_audio(chunk)
                time.sleep(0.01)  # 略微等待，模拟实时推流

            sr.stop()
            # 给回调函数留一点时间处理最终结果
            for _ in range(30):
                if self.result_text is not None:
                    break
                time.sleep(0.1)

            return self.result_text

        except Exception as e:
            logger.error(f"❌ NLS SDK 运行崩溃: {e}")
            return None

    def parse_voice_intent(self, text):
        """
        利用硬编码匹配 + LLM 兜底，解析语音指令
        """
        if not text:
            return {"action": "NONE"}

        text_lower = text.lower()

        # 智能助手 (Index 0)
        if any(kw in text_lower for kw in ["助手", "问答", "对话", "咨询"]):
            return {"action": "NAVIGATE", "index": 0}
        # 备忘录 (Index 1)
        if any(kw in text_lower for kw in ["备忘录", "笔录", "记一下", "备忘"]):
            return {"action": "NAVIGATE", "index": 1}
        if any(kw in text_lower for kw in ["天气", "气象", "风力", "下雨", "气温", "工地环境"]):
            return {
                "action": "NAVIGATE",
                "index": 2,
                "sub_mode": "weather"
            }
        if any(kw in text_lower for kw in ["水平", "垂直", "平衡", "靠尺"]):
            print("跳转到平衡仪")
            return {
                "action": "NAVIGATE",
                "index": 2,
                "sub_mode": "level"
            }
        if any(kw in text_lower for kw in ["指南针", "罗盘", "方向", "经纬"]):
            print("跳转到指南针")
            return {
                "action": "NAVIGATE",
                "index": 2,
                "sub_mode": "compass"
            }
        if any(kw in text_lower for kw in ["日报", "报告", "总结", "巡检记录","日志"]):
            # 逻辑：日报功能属于“工具”栏(index 2)的一个具体子功能
            print("进入日志界面")
            return {
                "action": "NAVIGATE",
                "index": 2,  # 工具箱 Tab
                "sub_mode": "report"  # 明确标识要跳转到报告详情页
            }
        if (any(kw in text_lower for kw in ["退出", "关闭"]) and any(kw in text_lower for kw in ["日报", "报告", "总结", "巡检记录","日志"])
                or any(kw in text_lower for kw in ['回到',"返回"])) and any(kw in text_lower for kw in ['主页']):
            print("返回主页")
            return {
                "action": "NAVIGATE",
                "index": 3,  # 默认回个人中心
                "msg": "back"
            }
        # 实用工具 (Index 2) - 增加子模式识别
        if any(kw in text_lower for kw in ["工具"]):
            # 细化子模式
            sub_mode = "none"
            if any(kw in text_lower for kw in ["水平", "垂直", "平衡"]):
                sub_mode = "level"
            elif any(kw in text_lower for kw in ["指南针", "罗盘", "方向"]):
                sub_mode = "compass"

            return {
                "action": "NAVIGATE",
                "index": 2,
                "sub_mode": sub_mode
            }
        # 个人中心 (Index 3)
        if any(kw in text_lower for kw in ["个人", "我的", "设置", "中心","宗新","综星"]):
            return {"action": "NAVIGATE", "index": 3}
        # --- 2. 硬编码：硬件控制 (手电筒) ---
        if any(kw in text_lower for kw in ["灯", "手电", "照明","等","登"]):
            if any(kw in text_lower for kw in ["开", "启", "亮"]):
                return {"action": "HARDWARE", "name": "torch", "value": "on"}
            if any(kw in text_lower for kw in ["关", "灭", "熄"]):
                return {"action": "HARDWARE", "name": "torch", "value": "off"}
            if any(kw in text_lower for kw in ["换", "切", "变"]):
                return {"action": "HARDWARE", "name": "torch", "value": "toggle"}

        # --- 3. LLM 兜底 (线程池 4s 超时) ---
        def call_llm():
            # 提示词增加 sub_mode 的约束
            prompt = (
                f"你是一个意图解析器。请将输入解析为 JSON。\n"
                f"1. 跳转: 'NAVIGATE', index(0助手,1备忘,2工具,3个人)。"
                f"若index为2, 识别sub_mode('level'水平仪, 'compass'指南针)。\n"
                f"2. 硬件: 'HARDWARE', name:'torch', value('on','off','toggle')。\n"
                f"输入: '{text}'"
            )
            generator = get_llm_driver("glm-4.7-flash-free")
            full_response = ""
            for chunk in generator.generate_stream(prompt):
                full_response += chunk
            return full_response

        try:
            with concurrent.futures.ThreadPoolExecutor(max_workers=1) as executor:
                future = executor.submit(call_llm)
                try:
                    full_response = future.result(timeout=4.0)
                    clean_json = full_response.replace('```json', '').replace('```', '').strip()
                    result = json.loads(clean_json)
                    return result
                except concurrent.futures.TimeoutError:
                    return {"action": "NONE", "msg": "llm_timeout"}
        except Exception as e:
            print(f"❌ LLM 解析异常: {e}")
            return {"action": "NONE"}


voice_service = AliyunVoiceService()