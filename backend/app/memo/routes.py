from flask import Blueprint, request, jsonify
from app import db
from app.models import Memo

memo_bp = Blueprint("memo", __name__, url_prefix="/api/memo")

# 保存备忘录（新建/编辑）
@memo_bp.route("/save", methods=["POST"])
def save_memo():
    data = request.get_json()
    user_id = data.get("user_id")
    date = data.get("date")
    title = data.get("title")
    content = data.get("content")
    item_id = data.get("id")

    if item_id:
        memo = Memo.query.filter_by(id=item_id, user_id=user_id).first()
        if memo:
            memo.title = title
            memo.content = content
            db.session.commit()
        return jsonify({"code": 200})

    new_memo = Memo(
        user_id=user_id,
        date=date,
        title=title,
        content=content,
        status=0
    )
    db.session.add(new_memo)
    db.session.commit()
    return jsonify({"code": 200})

# ==============================
# 【已修复】列表接口 → 返回 id + status
# ==============================
@memo_bp.route("/list", methods=["POST"])
def list_memo():
    data = request.get_json()
    user_id = data.get("user_id")
    memos = Memo.query.filter_by(user_id=user_id).all()
    
    res = []
    for m in memos:
        res.append({
            "id": m.id,
            "date": m.date,
            "title": m.title,
            "content": m.content,
            "status": m.status
        })

    return jsonify({"code": 200, "data": res})

# 获取单天备忘录
@memo_bp.route("/get", methods=["POST"])
def get_memo():
    data = request.get_json()
    user_id = data.get("user_id")
    date = data.get("date")
    memo = Memo.query.filter_by(user_id=user_id, date=date).first()
    if memo:
        return jsonify({"code": 200, "data": {"title": memo.title, "content": memo.content}})
    return jsonify({"code": 200, "data": {"title": "", "content": ""}})

# ==============================
# 【已修复】删除 → 按 ID 删除
# ==============================
@memo_bp.route("/delete", methods=["POST"])
def delete_memo():
    data = request.get_json()
    user_id = data.get("user_id")
    memo_id = data.get("id")

    memo = Memo.query.filter_by(id=memo_id, user_id=user_id).first()

    if memo:
        db.session.delete(memo)
        db.session.commit()
        return jsonify({"code": 200, "msg": "删除成功"})
    
    return jsonify({"code": 404, "msg": "备忘录不存在"})

# 获取某月有备忘录的日期
@memo_bp.route("/month", methods=["POST"])
def get_month_memos():
    return jsonify({"code": 200, "data": []})

# ==============================
# 【已修复】完成/取消完成 → 按 ID 切换
# ==============================
@memo_bp.route("/finish", methods=["POST"])
def finish_memo():
    data = request.get_json()
    user_id = data.get("user_id")
    memo_id = data.get("id")

    memo = Memo.query.filter_by(id=memo_id, user_id=user_id).first()

    if memo:
        memo.status = 1 if memo.status == 0 else 0
        db.session.commit()
        return jsonify({"code": 200, "msg": "状态已更新"})
    
    return jsonify({"code": 404, "msg": "找不到该备忘录"})