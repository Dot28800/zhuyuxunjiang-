# backend/services/assistant_service.py

import json
import logging
import os
from datetime import datetime

from app.extensions import db
from app.models import ChatSession, ChatMessage,WorkReport
from rag_modules.text_retriever import TextRetriever

from rag_modules.generation import get_llm_driver

from rag_modules.relational_retriever import RelationalRetriever
from rag_modules.vision_retriever import VisionRetriever
logger = logging.getLogger(__name__)


class AssistantService:
    def __init__(self):
        self.text_retriever = TextRetriever()
        self.relational_retriever = RelationalRetriever()
        self.vision_retriever=VisionRetriever()
        # 目前默认使用 GLM 驱动，未来可扩展
        #self.generator = GLM47FlashDriver()


    # --- 2. 内部辅助方法：历史加载与存储 ---
    def _get_history(self, session_id, limit=8):
        """捞取数据库中该会话的历史对话，转为大模型所需的 messages 格式"""
        if not session_id:
            return []

        # 获取最近的消息记录（按时间升序）
        msgs = ChatMessage.query.filter_by(session_id=session_id) \
            .order_by(ChatMessage.timestamp.asc()).all()

        # 截取最近的 N 条，避免 Context 过长
        recent_msgs = msgs[-limit:] if len(msgs) > limit else msgs

        return [{"role": m.role, "content": m.content,"msg_mode":m.msg_mode,
                 "input_image_url":m.input_image_url,
                 "output_image_url":m.response_image_url} for m in recent_msgs]

    def _save_message(self, session_id, user_query, assistant_answer, mode, sources=None):
        """将一次交互完整的存入数据库"""
        try:
            # 保存用户提问
            user_msg = ChatMessage(
                session_id=session_id,
                role='user',
                content=user_query,
                msg_mode=mode
            )
            # 保存助手回答
            assistant_msg = ChatMessage(
                session_id=session_id,
                role='assistant',
                content=assistant_answer,
                msg_mode=mode,
                search_sources=sources if isinstance(sources, list) else []
            )
            db.session.add(user_msg)
            db.session.add(assistant_msg)

            # 更新会话标题 (如果是第一条消息)
            session = ChatSession.query.get(session_id)
            if session and session.title == "新会话":
                session.title = user_query[:15] + ("..." if len(user_query) > 15 else "")

            db.session.commit()
        except Exception as e:
            db.session.rollback()
            logger.error(f"Failed to save message to DB: {e}")

    # --- 3. 会话管理逻辑 (供 Routes 调用) ---
    def create_new_session(self, user_id, mode='normative'):
        """为 Flutter 端创建并返回一个新的会话 ID"""
        new_session = ChatSession(user_id=user_id, mode=mode)
        db.session.add(new_session)
        db.session.commit()
        return new_session.session_id

    def delete_session(self, session_id):
        """物理删除会话及其关联的所有消息 (cascade)"""
        session = ChatSession.query.get(session_id)
        if session:
            db.session.delete(session)
            db.session.commit()
            return True
        return False

    def get_user_sessions(self, user_id):
        """获取用户的所有历史会话列表"""
        return ChatSession.query.filter_by(user_id=user_id) \
            .order_by(ChatSession.created_at.desc()).all()

    def get_session_messages(self, session_id):
        """回显某个会话的所有历史对话记录"""
        return ChatMessage.query.filter_by(session_id=session_id) \
            .order_by(ChatMessage.timestamp.asc()).all()

    def get_normative_answer_stream(self, user_query, session_id, top_k=3, llm_config=None):
        model_name = llm_config.get('model') if llm_config else "glm-4.7-flash-free"
        generator = get_llm_driver(model_name)

        # 2. A. 检索规程内容 (RAG)
        context_docs = self.text_retriever.search(user_query, top_k=top_k)
        # 🔍 调试打印 1：检查检索器直接返回的对象结构
        '''print(f"\nDEBUG_SOURCE: [1. 检索原始结果] 数量: {len(context_docs)}")
        if context_docs:
            print(f"DEBUG_SOURCE: [1. 检索原始结果] 第一条内容详情: {context_docs[0]}")'''

        enriched_context = []
        for i, doc in enumerate(context_docs):
            source_name = doc.get('source') or doc.get('metadata', {}).get('source', '未知规范')
            content = doc.get('content', '')
            # 给每一段内容打上编号和来源标签
            enriched_context.append(f"【资料{i + 1} / 出处：{source_name}】\n{content}")

        context_text = "\n\n".join(enriched_context)

        unique_sources = context_docs

        # 🔍 调试打印 2：检查提取后的结果
        '''print(f"DEBUG_SOURCE: [2. 提取后的 sources]: {sources}")
        print(f"DEBUG_SOURCE: [3. 去重后的 unique_sources]: {unique_sources}")'''

        history = self._get_history(session_id, limit=2)
        prompt = (f"你叫筑语巡匠，是一个用于解答施工过程的各类装配和验收标准参数的智能体。请依据以下工程规范内容回答问题。\n\n"
                  f"规范内容：\n{context_text}\n\n"
                  f"用户问题：\n{user_query},要求："
                  f"""1.输出要严谨，尽可能按照给定的规范内容来，对于未涉及的技术性问题请坦白承认不知道，不要随机输出；对于其余非技术性的打招呼等问题请礼貌回应；
                    2.历史记录不都是有用的，请重点关注用户的问题本身，不要过多被历史记录干扰，只有当用户问题依赖上下文的时候才关注历史记录；
                    3.输出尽可能凝练简洁，但是知识库参考信息给出的必要关键信息不能省略，用参数、数据说话，不要过多冗余赘述;
                    4.若涉及多个规范，且规范来源可考，请在对应的回答段落末尾标注出处（如：参考自《XXX规范》）。
                    """)
        print(f"最终提示词：{prompt}")

        # --- 第一步：发送给前端 ---
        yield {"type": "sources", "content": unique_sources}

        full_answer = ""
        for chunk in generator.generate_stream(prompt, history=history, llm_config=llm_config):
            full_answer += chunk
            yield {"type": "content", "content": chunk}

        # --- 第三步：持久化 ---
        # 🔍 调试打印 3：确认保存前 unique_sources 的值
        #print(f"DEBUG_SOURCE: [4. 进入持久化前] unique_sources: {unique_sources}")
        self._persistence_chat(session_id, user_query, full_answer, unique_sources,"normative")

        yield {"type": "done"}

    def get_relational_answer_stream(self, user_query, session_id, top_k=2, llm_config=None):
        """
        模式二核心逻辑：关联检索 -> 图片/图谱定位 -> 大模型生成 -> 自动退化
        优化：增强 Source 字段的知识丰富度
        """
        model_name = llm_config.get('model') if llm_config else "glm-4.7-flash-free"
        generator = get_llm_driver(model_name)
        print(f"\n🧠 [AssistantService] 模式二启动：处理 '{user_query}'")

        # A. 执行关联检索 (图谱 + 图片锚点 + JSON节点)
        relational_results = self.relational_retriever.search(user_query, top_k=top_k)

        # B. 核心退化逻辑：如果没有匹配到锚点，无缝切换到模式一
        if not relational_results:
            print("⚠️ [AssistantService] 模式二未命中锚点，自动切换到模式一 (TextRetriever)...")
            yield from self.get_normative_answer_stream(user_query, session_id, top_k=3, llm_config=llm_config)
            return

        # C. 准备上下文：合并 JSON 章节内容和图谱专家提示
        context_text = ""
        unique_sources = []

        for res in relational_results:
            # 构建给大模型的检索上下文
            print("包含的字段：",res.keys())
            context_text += f"【章节层级：{res['hierarchy']} - {res['chapter_title']}】\n"
            context_text += f"工法正文：{res['content']}\n"

            expert_tips_str = ""
            if res['expert_tips']:
                expert_tips_str = "; ".join(res['expert_tips'])
                context_text += f"图谱专家提示：{expert_tips_str}\n"
            context_text += "-" * 20 + "\n"

            # ✅ 核心优化：组装结构化来源信息，包含完整正文和图谱建议
            # 这里的字段将直接映射到前端的“查看依据”面板
            unique_sources.append({
                "title": res['chapter_title'],  # 节点标题
                "hierarchy": res['hierarchy'],  # 章节路径
                "content": res['content'],  # 完整的工法正文内容
                "expert_tips": res['expert_tips'],  # 来自 Neo4j 的专家建议列表
                "source_type": "relational_json",  # 标记来源类型
                "image_ref": res['target_image']  # 关联的标准图名
            })

        # D. 构造模式二专属 Prompt
        history = self._get_history(session_id, limit=2)
        prompt = f"""你叫筑语巡匠，是一位资深的建筑施工质量验收专家。请根据以下提供的【工法节点内容】和【图谱提示】，为用户总结一套简明、专业的施工操作指南。

    【参考工法素材】：
    {context_text}

    【用户问题】：
    {user_query}

    请输出：
    1. 针对性的操作步骤总结（结合工法内容）。
    2. 施工过程中的质量控制要点。
    3. 专家特别提醒（基于图谱提示）。
    4. 回答尽可能简洁凝练易懂，不要过长。
    5. 如果用户的问题不涉及具体的施工工艺和验收等方面，请你调用自己固有的知识储备礼貌的回复说自己不太懂这个问题，但是日常类似“你好“打招呼的语句也要正常礼貌回应。
    6. 历史记录不一定是和具体的用户问题相关的，请你注意鉴别。
    要求：回答语气专业且具有实操性，内容必须基于提供的参考素材。"""

        # E. 发射数据流
        # --- E1: 发送结构化来源 ---
        yield {"type": "sources", "content": unique_sources}

        # --- E2: 发送图片锚点 (取第一张最相关的作为标准对比图) ---
        target_img = relational_results[0]['target_image']
        yield {"type": "output_image_url", "content": target_img}

        # --- E3: 流式推送生成的文本 ---
        full_answer = ""
        for chunk in generator.generate_stream(prompt, history=history, llm_config=llm_config):
            full_answer += chunk
            yield {"type": "content", "content": chunk}

        # F. 持久化 (保存完整的 unique_sources 到数据库 ChatMessage 表)
        self._persistence_chat(
            session_id, user_query, full_answer, unique_sources,
            mode="relational",
            output_image_url=target_img
        )

        yield {"type": "done"}

    def get_vision_answer_stream(self, user_query, session_id, image_path, llm_config=None):
        """
        模式三核心逻辑：视觉匹配 -> 知识挂载 -> 专家系统分析
        优化：将识别到的“标准构件知识”全量存入 Source
        """
        model_name = llm_config.get('model') if llm_config else "glm-4.7-flash-free"
        generator = get_llm_driver(model_name)

        # A. 视觉检索：通过向量寻找最相似的标准图
        matched_images = self.vision_retriever.search(image_path, top_k=1)

        if not matched_images:
            yield {"type": "content", "content": "抱歉，系统未能识别该施工构件。请尝试更换角度拍摄或检查网络。"}
            yield {"type": "done"}
            return

        target_img_name = matched_images[0]['image_name']

        # B. 知识挂载：利用标准图名从 Relational 索引中提取 JSON 结构化数据
        lookup_data = self.relational_retriever.image_lookup.get(target_img_name)

        context_text = f"【系统视觉识别结论】：用户拍摄的是“{target_img_name}”相关的施工内容。\n"
        unique_sources = []

        if lookup_data:
            node = lookup_data['full_node']
            # C. 图谱增强：获取针对该构件的 Neo4j 专家提醒
            expert_tips = self.relational_retriever._query_kg_attributes(target_img_name)

            # 组装 Prompt 上下文
            context_text += f"【标准工法正文】：\n{node.get('content')}\n"
            if expert_tips:
                context_text += f"【专家质量提醒】：{'; '.join(expert_tips)}\n"

            # ✅ 核心优化：构建富文本 Source
            unique_sources.append({
                "title": f"识别结果：{node.get('title')}",
                "hierarchy": lookup_data['hierarchy'],
                "content": node.get('content'),  # 存入完整工法正文
                "expert_tips": expert_tips,  # 存入 Neo4j 专家建议
                "match_score": matched_images[0].get('score'),  # 可选：视觉匹配分数
                "source_type": "vision_matched_json"
            })

        # D. 构造识图专用 Prompt
        history = self._get_history(session_id, limit=4)
        prompt = f"""你叫筑语巡匠，是一位精通建筑施工规范的视觉分析专家。
    用户上传了一张现场施工照片，经系统图像算法匹配，该照片对应的标准件为：{target_img_name}。

    【参考的标准工法与规范】：
    {context_text}

    【用户提问】：
    {user_query if user_query else "请对该施工内容进行质量分析和指导。"}

    请执行以下任务：
    1. 确认并描述识别出的构件/工序。
    2. 结合“标准工法正文”，指出该工序的质量合格标准。
    3. 基于“专家质量提醒”，告知用户在该现场必须注意的风险点或验收盲区。
    4. 如果用户的问题涉及异常判断，请给出具体的排查建议。
    5. 回答尽可能简洁凝练易懂，不要过长。
    6. 如果用户的问题不涉及具体的施工工艺和验收等方面，请你调用自己固有的知识储备礼貌的回复说自己不太懂这个问题，但是日常类似“你好“打招呼的语句也要正常礼貌回应。"""

        # E. 流式响应
        # --- E1: 发送包含完整知识片段的来源 ---
        yield {"type": "sources", "content": unique_sources}

        # --- E2: 推送匹配到的“标准对比图”文件名 ---
        yield {"type": "output_image_url", "content": target_img_name}

        # --- E3: 流式推送文本分析结果 ---
        full_answer = ""
        for chunk in generator.generate_stream(prompt, history=history, llm_config=llm_config):
            full_answer += chunk
            yield {"type": "content", "content": chunk}

        # F. 持久化
        input_filename = os.path.basename(image_path)
        self._persistence_chat(
            session_id, user_query, full_answer, unique_sources,
            mode="vision",
            input_image_url=input_filename,
            output_image_url=target_img_name
        )
        yield {"type": "done"}

    def get_auto_answer_stream(self, user_query, session_id, image_path=None, llm_config=None):
        """
        模式四核心逻辑（Auto）：智能多模态 RAG
        流程：意图识别 -> [视觉检索 + 图谱关联] & [语义规程检索] -> 多模态 Prompt 注入 -> Qwen-VL/GLM 生成
        """
        # 1. 确定模型驱动：有图强制使用 Qwen-VL，无图默认使用 GLM
        if image_path and os.path.exists(image_path):
            model_name = llm_config.get('model', 'qwen3.5-plus') if llm_config else 'qwen3.5-plus'
        else:
            model_name = llm_config.get('model', 'gemini-3-flash-preview-free') if llm_config else 'gemini-3-flash-preview-free'

        generator = get_llm_driver(model_name)

        context_text = ""
        unique_sources = []
        target_img_name = None

        # 2. 核心分支：多路检索融合

        # A. 视觉路径：如果用户传了图，先进行视觉比对
        if image_path and os.path.exists(image_path):
            matched_images = self.vision_retriever.search(image_path, top_k=1)
            if matched_images:
                target_img_name = matched_images[0]['image_name']
                # 挂载图谱与 JSON 知识
                lookup_data = self.relational_retriever.image_lookup.get(target_img_name)
                if lookup_data:
                    node = lookup_data['full_node']
                    expert_tips = self.relational_retriever._query_kg_attributes(target_img_name)

                    # 注入视觉背景信息
                    context_text += f"【系统视觉识别结论】：画面识别为“{target_img_name}”。\n"
                    context_text += f"【关联工法条文】：{node.get('content')}\n"
                    if expert_tips:
                        context_text += f"【图谱专家提醒】：{'; '.join(expert_tips)}\n"

                    # 记录来源
                    unique_sources.append({
                        "title": f"视觉识别：{node.get('title')}",
                        "hierarchy": lookup_data['hierarchy'],
                        "content": node.get('content'),
                        "expert_tips": expert_tips,
                        "source_type": "auto_vision_rag"
                    })

        # B. 文本路径：只要有文字输入，就并行开展语义条文检索
        if user_query and len(user_query.strip()) > 0:
            text_docs = self.text_retriever.search(user_query, top_k=2)
            if text_docs:
                context_text += "\n【相关规程条文摘要】：\n"
                for d in text_docs:
                    context_text += f"- {d['content']} (来源：{d['source']})\n"
                    # 合并来源列表
                    unique_sources.append({
                        "title": d['title'],
                        "content": d['content'],
                        "source": d['source'],
                        "hierarchy": d['hierarchy'],
                        "source_type": "auto_text_rag"
                    })

        # 3. 构造综合 Prompt
        history = self._get_history(session_id, limit=6)
        system_prompt = "你叫筑语巡匠，是一位精通建筑施工规范与现场质检的专家。请结合系统检索到的专业背景和用户提供的图片（如有）进行综合分析。"

        final_prompt = f"""{system_prompt}
        【专业参考背景】：
        {context_text if context_text else "未检索到直接相关的标准条文，请根据通用建筑工程经验回答。"}

        【用户当前问题/指令】：
        {user_query if user_query else "请分析该现场施工情况。"}

        要求：
        1. 如果有图片，请对比“关联工法条文”分析实拍图是否合规。
        2. 引用背景资料时，请说明出处。
        3. 回答应具有实操指导意义。
        4. 回答应该尽可能表述核心意思，简洁凝练，不用过长；
        5. 如果用户的问题不涉及具体的施工工艺和验收等方面，请你调用自己固有的知识储备礼貌的回复说自己不太懂这个问题，但是日常类似“你好“打招呼的语句也要正常礼貌回应。
        """

        # 4. 流式发射数据
        # --- 发送来源 ---
        yield {"type": "sources", "content": unique_sources}

        # --- 如果有识别到的标准图，发送对比图名 ---
        if target_img_name:
            yield {"type": "output_image_url", "content": target_img_name}

        # --- 生成回答 ---
        full_answer = ""
        # 兼容性处理：如果是 QwenVLDriver，需要传 image_path 参数
        gen_params = {"prompt": final_prompt, "history": history, "llm_config": llm_config}
        if "qwen" in model_name.lower() and image_path:
            gen_params["image_path"] = image_path

        for chunk in generator.generate_stream(**gen_params):
            full_answer += chunk
            yield {"type": "content", "content": chunk}

        # 5. 对话持久化
        input_filename = os.path.basename(image_path) if image_path else None
        self._persistence_chat(
            session_id, user_query or "图片分析", full_answer, unique_sources,
            mode="auto",
            input_image_url=input_filename,
            output_image_url=target_img_name
        )
        yield {"type": "done"}


    def _persistence_chat(self, session_id, user_query, answer, sources,mode,input_image_url=None,output_image_url=None):
        """持久化保存：将用户提问、AI回答以及完整的 RAG 来源存入数据库"""
        try:
            processed_sources = []
            if isinstance(sources, list):
                for s in sources:
                    if isinstance(s, dict):
                        # 将模式二、三的富文本字典转为字符串
                        processed_sources.append(json.dumps(s, ensure_ascii=False))
                    else:
                        # 模式一的纯文本保持不变
                        processed_sources.append(str(s))
            # 1. 构造用户消息
            user_msg = ChatMessage(session_id=session_id, role='user', content=user_query,
                                   msg_mode=mode,input_image_url=input_image_url,response_image_url=output_image_url)

            # 2. 构造 AI 消息
            # 注意：这里直接传入 sources 列表，不要进行 .join 或只提取 content
            # SQLAlchemy 会自动将 list/dict 序列化为数据库中的 JSON 字符串
            assistant_msg = ChatMessage(
                session_id=session_id,
                role='assistant',
                content=answer,
                search_sources=processed_sources,
                msg_mode=mode,
                input_image_url=input_image_url,
                response_image_url=output_image_url
            )

            db.session.add(user_msg)
            db.session.add(assistant_msg)

            # 3. 更新会话标题
            session = ChatSession.query.get(session_id)
            if session and (session.title == "新会话" or not session.title):
                session.title = user_query[:15] + ("..." if len(user_query) > 15 else "")

            db.session.commit()
            logger.info(f"✅ 会话 {session_id} 消息已持久化，来源数: {len(sources) if sources else 0}")
        except Exception as e:
            logger.error(f"❌ 持久化失败: {str(e)}")
            db.session.rollback()

    def revoke_last_ai_response(self, session_id):
        """删除某个会话中最后一条助手的回复"""
        last_msg = ChatMessage.query.filter_by(session_id=session_id, role='assistant') \
            .order_by(ChatMessage.timestamp.desc()).first()
        if last_msg:
            db.session.delete(last_msg)
            db.session.commit()
            return True
        return False

    def generate_daily_report(self, user_id, date_str, force_refresh=False):
        """
        生成并持久化每日巡检报告
        :param user_id: 用户ID
        :param date_str: 日期字符串 (YYYY-MM-DD)
        :param force_refresh: 是否强制重新生成（覆盖旧报告）
        """
        existing_report=None
        new_report=None
        try:
            # 1. 解析日期
            target_date = datetime.strptime(date_str, '%Y-%m-%d').date()

            # 2. 检查是否已有报告
            existing_report = WorkReport.query.filter_by(
                user_id=user_id,
                report_date=target_date
            ).first()

            # 如果报告已存在且不需要强制刷新，直接返回缓存
            if existing_report and not force_refresh:
                logger.info(f"📅 发现已有日报缓存: {date_str} (User: {user_id})")
                print(f"📅 发现已有日报缓存: {date_str} (User: {user_id})")
                return {
                    "report_id": existing_report.report_id,
                    "title": existing_report.title,
                    "content": existing_report.content,
                    "summary": existing_report.summary,
                    "message_count": existing_report.message_count,
                    "updated_at": existing_report.updated_at.strftime('%Y-%m-%d %H:%M:%S')
                }

            # 3. 提取当日对话素材（仅提取 user 和 assistant 的对话）
            # 建议优化：可以根据 msg_mode 过滤，只提取 'normative' 或 'vision' 相关的巡检对话
            daily_msgs = ChatMessage.query.join(ChatSession).filter(
                ChatSession.user_id == user_id,
                db.func.date(ChatMessage.created_at) == target_date  # 👈 统一使用 created_at
            ).order_by(ChatMessage.created_at.asc()).all()

            # 调试：查看查询出的消息条数
            print(f"DEBUG: 用户 {user_id} 在 {target_date} 找到消息条数: {len(daily_msgs)}")

            if not daily_msgs:
                logger.warning(f"⚠️ 日期 {date_str} 无对话记录，无法生成报告")
                return None

            # 4. 拼装 Prompt 素材
            context_data = ""
            print(f"共找到{len(daily_msgs)}条对话记录")
            for m in daily_msgs:
                role_name = "【工程师】" if m.role == 'user' else "【智能助手】"
                context_data += f"{role_name}: {m.content}\n"
            #print("上下文:",context_data)
            # 5. 调用大模型生成结构化报告
            prompt = f"""你是一名专业的建筑工程监理。请根据以下当天的现场巡检对话记录，生成一份结构化的《施工巡检日报》。

            【巡检日期】：{date_str}
            【对话素材】：
            {context_data}

            要求：
            1. 使用标准的 Markdown 格式输出。
            2. 必须包含以下板块：
               - ## 1. 今日巡检概况（简述时间、地点、主要任务）
               - ## 2. 发现的问题与隐患（列出具体的违规或风险点）
               - ## 3. 依据的标准规范（引用相关的国家或行业标准条文）
               - ## 4. 处理建议与待办事项（给出明确的整改意见）
            3. 语气要专业、严谨、客观。如果素材中没有发现明显问题，请在第2板块写“今日未发现明显质量或安全隐患”。
            """

            generator = get_llm_driver("gpt-4.1-free")
            full_report_content = ""
            # 聚合生成结果
            for chunk in generator.generate_stream(prompt):
                full_report_content += chunk

            if not full_report_content:
                raise Exception("LLM 未能生成有效报告内容")

            # 6. 持久化存储（处理新增或覆盖逻辑）
            if existing_report:
                # 覆盖更新现有报告
                existing_report.title = f"{date_str} 施工巡检日报"
                existing_report.content = full_report_content
                existing_report.summary = full_report_content[:200].replace('\n', ' ') + "..."
                existing_report.message_count = len(daily_msgs)
                # updated_at 会由数据库 onupdate 自动更新
                logger.info(f"🔄 已覆盖更新旧日报: {date_str}")
            else:
                # 创建新报告
                new_report = WorkReport(
                    user_id=user_id,
                    report_date=target_date,
                    title=f"{date_str} 施工巡检日报",
                    content=full_report_content,
                    summary=full_report_content[:200].replace('\n', ' ') + "...",
                    message_count=len(daily_msgs)
                )
                db.session.add(new_report)
                logger.info(f"✅ 已生成新日报: {date_str}")

            db.session.commit()

            # 重新查询以获取最新的数据（包括 updated_at）
            current_report = existing_report or WorkReport.query.filter_by(user_id=user_id,
                                                                           report_date=target_date).first()

            return self._format_report_dict(existing_report or new_report)

        except Exception as e:
            db.session.rollback()  # ❌ 发生错误立即回滚
            logger.error(f"生成失败，尝试返回旧版本: {e}")
            # ✅ 关键修改：如果生成失败但数据库里有老报告，则返回老报告，不让前端报错
            if existing_report:
                return self._format_report_dict(existing_report)
            raise e  # 如果连老的都没有，再向上抛出错误

    def _format_report_dict(self, report):
        if report is None:
            return {}
        return {
            "report_id": report.report_id,
            "title": report.title,
            "content": report.content,
            "summary": report.summary,
            "message_count": report.message_count,
            "updated_at": report.updated_at.strftime('%Y-%m-%d %H:%M:%S')
        }

    def delete_last_message(self, session_id):
        """
        鲁棒性增强：
        1. 仅当最后一条消息是 'user' 时才删除。
        2. 如果删除后该会话已无任何消息，则自动删除整个会话。
        """
        try:
            # 1. 找到该会话中时间戳最新的一条消息
            last_msg = ChatMessage.query.filter_by(session_id=session_id) \
                .order_by(ChatMessage.timestamp.desc()).first()

            if not last_msg:
                logger.warning(f"Session {session_id} 下没有找到任何消息")
                return False, "未发现可删除的消息"

            # 2. 核心校验：确保角色是 'user'
            if last_msg.role != 'user':
                logger.info(f"Session {session_id} 最后一条消息角色为 {last_msg.role}，跳过删除")
                return False, f"当前状态不可撤回"

            # 3. 执行删除消息
            content_snippet = last_msg.content[:15]
            db.session.delete(last_msg)

            # 4. 关键优化：检查会话是否变空
            # 注意：此时 delete 还在 session 缓存中，尚未 commit，我们可以直接查询剩余数量
            remaining_count = ChatMessage.query.filter_by(session_id=session_id).count()

            # 因为 last_msg 还没 commit，如果 count 结果为 1，说明删掉这最后一条就没了
            # 或者更稳妥的做法是 delete 后直接看 count 是否为 0 (如果 flush 的话)
            # 这里我们用最直观的逻辑：如果当前只有这一条消息，则删会话
            session_deleted = False
            if remaining_count <= 1:
                session = ChatSession.query.get(session_id)
                if session:
                    db.session.delete(session)
                    session_deleted = True
                    logger.info(f"🗑️ 会话 {session_id} 已清空，触发整档删除")

            db.session.commit()

            msg = "已成功撤回并清理空会话" if session_deleted else "已成功撤回最后一条提问"
            logger.info(f"✅ 执行完成: {msg} [{content_snippet}...]")

            return True, msg

        except Exception as e:
            db.session.rollback()
            logger.error(f"❌ 删除逻辑发生异常: {e}")
            return False, f"系统错误: {str(e)}"