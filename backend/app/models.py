# backend/app/models.py
# --- 添加了时间戳的版本 ---

from .extensions import db, bcrypt
import datetime
import pytz

# 定义北京时区
beijing_tz = pytz.timezone('Asia/Shanghai')


# 一个辅助函数，用于获取当前的北京时间
def get_beijing_time():
    return datetime.datetime.now(beijing_tz)


class User(db.Model):
    user_id = db.Column(db.Integer, primary_key=True)
    phone_number = db.Column(db.String(20), unique=True, nullable=False)
    username = db.Column(db.String(80), nullable=True)
    password_hash = db.Column(db.String(128), nullable=True)

    # 个人信息相关
    avatar_url = db.Column(db.String(500), nullable=True)  # 头像地址（/assets/profiles/...）
    is_active = db.Column(db.Boolean, nullable=False, default=True)  # 账号是否有效，支持“注销”软删除

    # --- 新增字段 ---
    # default=get_beijing_time 会在创建记录时自动设置为当前的北京时间
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=get_beijing_time)

    # last_login_at 也在创建时设置，并在每次登录时手动更新
    last_login_at = db.Column(db.DateTime(timezone=True), nullable=False, default=get_beijing_time)

    def set_password(self, password):
        self.password_hash = bcrypt.generate_password_hash(password).decode('utf-8')

    def check_password(self, password):
        if not self.password_hash:
            return False
        return bcrypt.check_password_hash(self.password_hash, password)

    def __repr__(self):
        return f'<User {self.phone_number}>'


class ChatSession(db.Model):
    """会话：管理一组具有连续记忆的对话流"""
    __tablename__ = 'chat_sessions'

    session_id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey('user.user_id'), nullable=False)
    title = db.Column(db.String(255), nullable=False, default="新会话")

    # 初始默认模式，仅作为 UI 的初始状态参考
    mode = db.Column(db.String(50), nullable=False, default="auto")

    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=get_beijing_time)

    # 关系映射：获取此会话下的所有历史消息
    messages = db.relationship('ChatMessage', backref='session', lazy=True, cascade="all, delete-orphan")

    def __repr__(self):
        return f'<ChatSession {self.id}: {self.title}>'


class ChatMessage(db.Model):
    """消息：记录单次交互，支持独立模式及可选附件"""
    __tablename__ = 'chat_messages'

    msg_id = db.Column(db.Integer, primary_key=True)
    session_id = db.Column(db.Integer, db.ForeignKey('chat_sessions.session_id'), nullable=False)

    role = db.Column(db.String(20), nullable=False)  # 'user' 或 'assistant'
    content = db.Column(db.Text, nullable=False)

    # 核心灵活性：记录本次交互实际采用的处理模式
    msg_mode = db.Column(db.String(50), nullable=True)

    # 可选附件：对称设计，无图时保持 NULL
    input_image_url = db.Column(db.String(500), nullable=True)
    response_image_url = db.Column(db.String(500), nullable=True)

    # 结构化引用：用于 RAG 溯源
    search_sources = db.Column(db.JSON, nullable=True)

    # 时间戳：显式记录，用于前端对话排序和时间显示
    timestamp = db.Column(db.DateTime(timezone=True), nullable=False, default=get_beijing_time)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=get_beijing_time)

    def __repr__(self):
        return f'<ChatMessage {self.role} mode={self.msg_mode} @ {self.timestamp}>'


class WorkReport(db.Model):
    """工作报告：按日期聚合用户当天的巡检内容"""
    __tablename__ = 'work_reports'

    report_id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey('user.user_id'), nullable=False)

    # 1. 报告所属的日期
    report_date = db.Column(db.Date, nullable=False)

    # 2. 报告标题
    title = db.Column(db.String(255), nullable=False)

    # 3. 大模型生成的 Markdown 全文
    content = db.Column(db.Text, nullable=False)

    # 4. 摘要（建议把长度增加到 1000 或设为 Text，防止 AI 总结太长报错）
    summary = db.Column(db.Text, nullable=True)

    # 5. 元数据：本次报告参考的消息条数（可选，方便调试）
    message_count = db.Column(db.Integer, default=0)

    # 6. 时间戳：创建与更新
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=get_beijing_time)
    updated_at = db.Column(db.DateTime(timezone=True), nullable=False, default=get_beijing_time, onupdate=get_beijing_time)

    # --- 核心修改：复合唯一索引 ---
    # 确保一个用户在同一天只能有一条记录
    __table_args__ = (
        db.UniqueConstraint('user_id', 'report_date', name='_user_report_date_uc'),
    )

    def __repr__(self):
        return f'<WorkReport {self.report_date} user={self.user_id}>'

from app import db

class Memo(db.Model):
    __tablename__ = "memo"
    id = db.Column(db.Integer, primary_key=True, autoincrement=True)
    user_id = db.Column(db.String(50), nullable=False)  # 👈 改回varchar，和数据库一致
    date = db.Column(db.String(50), nullable=False)
    title = db.Column(db.String(255))
    content = db.Column(db.Text, nullable=False)
    status = db.Column(db.Integer, default=0)
