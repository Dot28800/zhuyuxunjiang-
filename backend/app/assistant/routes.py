# backend/app/assistant/routes.py
import json
import os
import uuid

from flask import current_app
from werkzeug.utils import secure_filename
from flask import Blueprint, request, jsonify, Response, stream_with_context
from services.assistant_service import AssistantService
from services.voice_service import  AliyunVoiceService


assistant_bp = Blueprint('assistant', __name__)
assistant_service = AssistantService()
voice_service=AliyunVoiceService()

# --- 1. 对话核心接口 ---

@assistant_bp.route('/chat/normative', methods=['POST'])
def chat_normative():
    """
    模式一：验收规范标准问答
    请求体: { "message": "...", "session_id": 123, "model": "...", ... }
    """
    data = request.json
    user_query = data.get('message')
    session_id = data.get('session_id')  # ID 现在从 JSON 中获取

    if not user_query or not session_id:
        return jsonify({"success": False, "message": "消息内容和会话ID不能为空"}), 400

    llm_config = {
        "model": data.get('model', 'kimi-for-coding-free'),
        "temperature": float(data.get('temperature', 0.7)),
        "max_tokens": int(data.get('max_tokens', 8192)),
        "thinking":'disabled',
        #"thinking": data.get('thinking', 'disabled')
    }
    print("实际传入的参数：",llm_config)

    def generate():
        # 调用流式 Service
        for chunk in assistant_service.get_normative_answer_stream(
            user_query=user_query,
            session_id=session_id,
            llm_config=llm_config # 这里依然包含你传过来的 model, temperature 等
        ):
            yield json.dumps(chunk) + "\n"

    return Response(stream_with_context(generate()), mimetype='application/json-seq')

@assistant_bp.route('/chat/process', methods=['POST'])
def chat_process():
    """
    模式二：施工流程 / 关联检索问答

    请求体:
    {
        "message": "...",
        "session_id": 123,
        "model": "...",
        "temperature": 0.7,
        "max_tokens": 8192
    }
    """

    data = request.json

    user_query = data.get('message')
    session_id = data.get('session_id')

    if not user_query or not session_id:
        return jsonify({
            "success": False,
            "message": "消息内容和会话ID不能为空"
        }), 400

    llm_config = {
        "model": data.get('model', 'kimi-for-coding-free'),
        "temperature": float(data.get('temperature', 0.7)),
        "max_tokens": int(data.get('max_tokens', 8192)),
        "thinking": 'disabled'
    }
    print("实际传入的参数：", llm_config)
    def generate():
        # ⭐ 关键：调用模式二 service
        for chunk in assistant_service.get_relational_answer_stream(
                user_query=user_query,
                session_id=session_id,
                llm_config=llm_config
        ):
            yield json.dumps(chunk) + "\n"

    return Response(
        stream_with_context(generate()),
        mimetype='application/json-seq'
    )


@assistant_bp.route('/chat/vision', methods=['POST'])
def chat_vision():
    """
    模式三：识图鉴别问答
    接收参数:
    - image: 图片文件 (File)
    - message: 用户提问 (Text)
    - session_id: 会话ID (Text)
    """
    # 1. 接收文件和其他字段
    if 'image' not in request.files:
        return jsonify({"success": False, "message": "未上传图片"}), 400

    file = request.files['image']
    user_query = request.form.get('message', '请识别这张图片')
    session_id = request.form.get('session_id')

    if not session_id:
        return jsonify({"success": False, "message": "会话ID不能为空"}), 400

    # 2. 保存用户上传的图片到本地
    # 建议路径: backend/data/assets/uploads/
    upload_dir = os.path.join(current_app.root_path, '..', 'data', 'assets', 'uploads')
    if not os.path.exists(upload_dir):
        os.makedirs(upload_dir)

    # 生成唯一文件名防止覆盖
    ext = os.path.splitext(file.filename)[1]
    filename = f"user_upload_{uuid.uuid4().hex}{ext}"
    temp_path = os.path.join(upload_dir, filename)
    file.save(temp_path)
    data=request.form
    llm_config = {
        "model": data.get('model', 'glm-4.7-flash-free'),
        "temperature": float(data.get('temperature', 0.7)),
        "max_tokens": int(data.get('max_tokens', 8192)),
    }
    print("实际传入的参数：", llm_config)
    def generate():
        # ⭐ 调用 AssistantService 中新增的模式三流式方法
        for chunk in assistant_service.get_vision_answer_stream(
                user_query=user_query,
                session_id=session_id,
                image_path=temp_path,  # 传入本地物理路径供检索器使用
                llm_config=llm_config
        ):
            yield json.dumps(chunk) + "\n"

    return Response(
        stream_with_context(generate()),
        mimetype='application/json-seq'
    )


@assistant_bp.route('/chat/auto', methods=['POST'])
def chat_auto():
    """
    模式四：智能综合问答 (Auto)
    支持:
    - 纯文本提问 (从 form 获取 message)
    - 图文结合提问 (从 files 获取 image)
    """
    # 1. 接收基础文本字段
    user_query = request.form.get('message', '')
    session_id = request.form.get('session_id')

    if not session_id:
        return jsonify({"success": False, "message": "会话ID不能为空"}), 400

    # 2. 处理图片上传逻辑 (完全复用模式三的保存逻辑)
    image_file = request.files.get('image')
    temp_path = None

    if image_file:
        # 确保上传目录存在
        upload_dir = os.path.join(current_app.root_path, '..', 'data', 'assets', 'uploads')
        if not os.path.exists(upload_dir):
            os.makedirs(upload_dir)

        # 生成唯一文件名防止冲突
        ext = os.path.splitext(image_file.filename)[1]
        filename = f"user_auto_{uuid.uuid4().hex}{ext}"
        temp_path = os.path.join(upload_dir, filename)
        image_file.save(temp_path)
        print(f"📸 [Auto模式] 图片已保存至: {temp_path}")

    # 3. 配置模型参数 (如果有传入则使用，否则默认 qwen3.5-plus 用于视觉)
    llm_config = {
        "model": request.form.get('model', 'qwen3.5-plus' if temp_path else 'glm-4.7-flash-free'),
        "temperature": float(request.form.get('temperature', 0.7)),
        "max_tokens": int(request.form.get('max_tokens', 4096))
    }

    def generate():
        # ⭐ 调用 AssistantService 中新增的 auto 流式方法
        for chunk in assistant_service.get_auto_answer_stream(
                user_query=user_query,
                session_id=session_id,
                image_path=temp_path,  # 可能为 None，内部已做退化处理
                llm_config=llm_config
        ):
            yield json.dumps(chunk) + "\n"

    # 使用 json-seq 格式返回流式数据
    return Response(
        stream_with_context(generate()),
        mimetype='application/json-seq'
    )


# --- 2. 会话管理接口 (对接 Flutter 侧边栏及历史展示) ---

@assistant_bp.route('/sessions/new', methods=['POST'])
def create_session():
    """开启一个新聊天"""
    data = request.json
    user_id = data.get('user_id')

    if not user_id:
        return jsonify({"success": False, "message": "未提供用户ID"}), 400

    try:
        # 强制设为规范模式
        new_id = assistant_service.create_new_session(user_id, mode='normative')
        return jsonify({"success": True, "data": {"session_id": new_id}})
    except Exception as e:
        print(str(e))
        return jsonify({"success": False, "message": str(e)}), 500


@assistant_bp.route('/sessions/display', methods=['POST'])
def list_sessions():
    """获取用户所有会话摘要"""
    data = request.json
    user_id = data.get('user_id')

    if not user_id:
        return jsonify({"success": False, "message": "未提供用户ID"}), 400

    try:
        sessions = assistant_service.get_user_sessions(user_id)
        session_list = [{
            "session_id": s.session_id,
            "title": s.title,
            "mode": s.mode,
            "created_at": s.created_at.strftime("%Y-%m-%d %H:%M:%S"),
        } for s in sessions]
        return jsonify({"success": True, "data": session_list})
    except Exception as e:
        return jsonify({"success": False, "message": str(e)}), 500


@assistant_bp.route('/sessions/delete', methods=['POST'])
def delete_session():
    """删除整个会话"""
    data = request.json
    session_id = data.get('session_id')

    if not session_id:
        return jsonify({"success": False, "message": "未提供会话ID"}), 400

    try:
        success = assistant_service.delete_session(session_id)
        return jsonify({"success": success, "message": "会话已删除" if success else "会话不存在"})
    except Exception as e:
        return jsonify({"success": False, "message": str(e)}), 500


# --- 3. 历史记录查询 ---

@assistant_bp.route('/history/show_chats', methods=['POST'])
def get_history():
    """加载特定会话的所有历史聊天记录"""
    data = request.json
    session_id = data.get('session_id')

    if not session_id:
        return jsonify({"success": False, "message": "未提供会话ID"}), 400

    try:
        messages = assistant_service.get_session_messages(session_id)
        history = [{
            "msg_id": m.msg_id,
            "role": m.role,
            "content": m.content,
            "sources": m.search_sources if m.search_sources else [],
            "timestamp": m.created_at.strftime("%Y-%m-%d %H:%M:%S"),  # 统一用created_at
            "input_image_url":m.input_image_url,
            "output_image_url":m.response_image_url,
        } for m in messages]
        return jsonify({"success": True, "data": history})
    except Exception as e:
        return jsonify({"success": False, "message": str(e)}), 500

@assistant_bp.route('/chat/revoke_last', methods=['POST'])
def revoke_last():
    data = request.json
    session_id = data.get('session_id')
    if assistant_service.revoke_last_ai_response(session_id):
        return jsonify({"success": True, "message": "最后一条回答已撤销"})
    return jsonify({"success": False, "message": "未找到可撤销的回答"})


@assistant_bp.route('/voice-command', methods=['POST'])
def handle_voice_command():
    audio_file = request.files.get('file')
    if not audio_file:
        return jsonify({"success": False, "error": "未收到音频"}), 400  # 保持格式一致

    # 1. ASR 阶段
    recognized_text = voice_service.recognize_speech(audio_file.read())
    if not recognized_text:
        # 即使没听清，也返回 success: True，但 action 为 NONE
        return jsonify({"success": True, "action": "NONE", "msg": "没听清"}), 200

    print("听到信息：", recognized_text)

    # 2. 调用 LLM 进行意图解析
    intent = voice_service.parse_voice_intent(recognized_text)

    # 3. ✅ 核心修改：手动注入 success: True 确保对接前端的 ApiResponse
    return jsonify({
        "success": True,
        "message": "识别成功",
        "data": {
            "text": recognized_text,
            **intent
        }
    })


@assistant_bp.route('/report/generate', methods=['POST'])
def get_report():
    """
    获取或生成指定日期的一键总结报告
    请求体: {
        "user_id": 1,
        "date": "2026-03-04",
        "force_refresh": false
    }
    """
    data = request.json
    if not data:
        return jsonify({"success": False, "message": "无效的请求体"}), 400

    user_id = data.get('user_id')
    date_str = data.get('date')  # 格式: YYYY-MM-DD
    # 新增：获取强制刷新参数，默认为 False
    force_refresh = data.get('force_refresh', False)

    if not user_id or not date_str:
        return jsonify({"success": False, "message": "用户ID和日期不能为空"}), 400

    try:
        # ✅ 对接 Service：传入 force_refresh 参数
        report_data = assistant_service.generate_daily_report(
            user_id=user_id,
            date_str=date_str,
            force_refresh=force_refresh
        )

        # 情况 A: 当天确实没数据，Service 返回 None
        if not report_data:
            return jsonify({
                "success": True,
                "data": None,
                "message": f"{date_str} 当天没有巡检记录，无法生成日报。"
            }), 200

        # 情况 B: 成功获取或生成报告
        # 注意：此时的 report_data 已经包含了 report_id, content, updated_at 等
        return jsonify({
            "success": True,
            "data": report_data,
            "message": "报告已就绪"
        }), 200

    except Exception as e:
        # 记录详细日志以便排查
        current_app.logger.error(f"Generate report error: {str(e)}")
        return jsonify({
            "success": False,
            "message": f"服务器生成报告失败，请稍后重试"
        }), 500


@assistant_bp.route('/chat/delete_last', methods=['POST'])
def delete_last_message():
    """
    显式接口：用于用户点击“中止”时，删除刚刚存入数据库的提问
    要求：最后一条消息必须是 'user' 角色
    """
    data = request.json
    if not data or 'session_id' not in data:
        return jsonify({"success": False, "message": "缺少 session_id"}), 400

    session_id = data.get('session_id')

    # 接收 Service 返回的状态和消息
    success, message = assistant_service.delete_last_message(session_id)

    return jsonify({
        "success": success,
        "message": message
    })