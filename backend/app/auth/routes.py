# backend/app/auth/routes.py
# --- 严格遵循蓝图的最终版本 ---
import traceback
import os
import uuid

from flask import request, jsonify, current_app
from . import auth_bp
from services.auth_service import auth_service
from app.models import User
from app.extensions import db
import jwt

# --- /code 接口保持不变 ---
@auth_bp.route('/code', methods=['POST'])
def send_code():
    data = request.get_json()
    phone = data.get('phone')
    if not phone:
        return jsonify({"success": False, "message": "Phone number is required"}), 400
    try:
        auth_service.send_verification_code(phone)
        return jsonify({"success": True, "message": "Verification code sent successfully."}), 200
    except Exception as e:
        print("出现错误：",str(e))
        return jsonify({"success": False, "message": str(e)}), 500

# --- /register/phone 接口不变 ---
@auth_bp.route('/register/phone', methods=['POST'])
def register_by_phone():
    data = request.get_json()
    phone = data.get('phone')
    password = data.get('password')
    code = data.get('code')
    if not all([phone, password, code]):
        return jsonify({"success": False, "message": "Phone, password, and code are required"}), 400
    try:
        token,uid = auth_service.register_with_phone(phone, password, code)
        return jsonify({"success": True, "data": {"token": token,"user_id":uid}}), 200
    except ValueError as e:
        return jsonify({"success": False, "message": str(e)}), 400
    except Exception as e:
        print("error:",str(e))
        traceback.print_exc()
        return jsonify({"success": False, "message": "An internal server error occurred"}), 500

# --- 接口路径和逻辑对齐蓝图: POST /login/phone ---
@auth_bp.route('/login/password', methods=['POST'])
def login_by_phone_password():
    data = request.get_json(silent=True)
    print(data)
    phone = data.get('phone')
    password = data.get('password')
    if not phone or not password:
        return jsonify({"success": False, "message": "Phone and password are required"}), 400
    try:
        token,uid = auth_service.login_with_phone_password(phone, password)
        return jsonify({"success": True, "data": {"token": token,"user_id":uid}}), 200
    except ValueError as e:
        return jsonify({"success": False, "message": str(e)}), 400
    except Exception as e:
        traceback.print_exc()  # 这会将详细的报错堆栈打印到控制台
        return jsonify({"success": False, "message": "Internal error"}), 500

# --- /login/code 接口不变 ---
@auth_bp.route('/login/code', methods=['POST'])
def login_by_code():
    data = request.get_json()
    phone = data.get('phone')
    code = data.get('code')
    if not phone or not code:
        return jsonify({"success": False, "message": "Phone and code are required"}), 400
    try:
        token,uid = auth_service.login_with_code(phone, code)
        return jsonify({"success": True, "data": {"token": token,"user_id":uid}}), 200
    except ValueError as e:
        return jsonify({"success": False, "message": str(e)}), 400
    except Exception as e:
        print("出现错误：",str(e))
        return jsonify({"success": False, "message": str(e)}), 500


# ---- 内部辅助：从 JWT 中解析当前用户 ----
def _get_current_user():
    auth_header = request.headers.get('Authorization', '')
    if not auth_header.startswith('Bearer '):
        return None, ("Authorization header missing or invalid", 401)
    token = auth_header.split(' ', 1)[1].strip()
    try:
        payload = jwt.decode(
            token,
            current_app.config['SECRET_KEY'],
            algorithms=["HS256"]
        )
    except Exception:
        return None, ("Invalid or expired token", 401)

    user_id = payload.get('user_id')
    if not user_id:
        return None, ("Invalid token payload", 401)
    user = User.query.get(user_id)
    if not user or not getattr(user, "is_active", True):
        return None, ("User not found or inactive", 401)
    return user, None


@auth_bp.route('/me', methods=['GET'])
def get_profile():
    """
    获取当前登录用户的基础信息：手机号、用户名、头像等
    """
    user, error = _get_current_user()
    if error:
        msg, code = error
        return jsonify({"success": False, "message": msg}), code

    return jsonify({
        "success": True,
        "data": {
            "user_id": user.user_id,
            "phone_number": user.phone_number,
            "username": user.username,
            "avatar_url": user.avatar_url
        }
    }), 200


@auth_bp.route('/me/username', methods=['POST'])
def update_username():
    """
    修改用户名（需要登录，且全局唯一，不能与他人重名）
    """
    user, error = _get_current_user()
    if error:
        msg, code = error
        return jsonify({"success": False, "message": msg}), code

    data = request.get_json() or {}
    new_username = data.get('username', '').strip()
    if not new_username:
        return jsonify({"success": False, "message": "用户名不能为空"}), 400

    # 检查是否被他人占用
    exists = User.query.filter(
        User.username == new_username,
        User.user_id != user.user_id
    ).first()
    if exists:
        return jsonify({"success": False, "message": "该用户名已被占用，请更换一个"}), 400

    user.username = new_username
    db.session.commit()

    return jsonify({"success": True, "message": "用户名修改成功"}), 200


@auth_bp.route('/me/avatar', methods=['POST'])
def update_avatar():
    """
    修改头像：接收前端上传的图片文件，保存到 data/assets/profiles，返回可访问的 URL。
    Flutter 端可以通过拍照或相册选择后，以 multipart/form-data 上传字段名 avatar。
    """
    user, error = _get_current_user()
    if error:
        msg, code = error
        return jsonify({"success": False, "message": msg}), code

    if 'avatar' not in request.files:
        return jsonify({"success": False, "message": "缺少头像文件字段 avatar"}), 400

    file = request.files['avatar']
    if file.filename == '':
        return jsonify({"success": False, "message": "文件名不能为空"}), 400

    # 简单的后缀校验
    ext = os.path.splitext(file.filename)[1].lower()
    if ext not in ['.jpg', '.jpeg', '.png', '.webp']:
        return jsonify({"success": False, "message": "仅支持 jpg/jpeg/png/webp 图片格式"}), 400

    # 保存到 backend/data/assets/profiles 目录
    base_dir = os.path.abspath(os.path.join(current_app.root_path, '..'))
    profiles_dir = os.path.join(base_dir, 'data', 'assets', 'profiles')
    os.makedirs(profiles_dir, exist_ok=True)

    filename = f"user_{user.user_id}_{uuid.uuid4().hex}{ext}"
    save_path = os.path.join(profiles_dir, filename)
    file.save(save_path)

    # 通过 Flask 静态路由 /assets/profiles/<filename> 对外暴露
    avatar_url = f"/assets/profiles/{filename}"
    user.avatar_url = avatar_url
    db.session.commit()

    return jsonify({"success": True, "message": "头像更新成功", "data": {"avatar_url": avatar_url}}), 200


@auth_bp.route('/password/change', methods=['POST'])
def change_password():
    """
    修改密码：需要登录 & 旧密码校验通过
    """
    user, error = _get_current_user()
    if error:
        msg, code = error
        return jsonify({"success": False, "message": msg}), code

    data = request.get_json() or {}
    old_password = data.get('old_password')
    new_password = data.get('new_password')
    if not old_password or not new_password:
        return jsonify({"success": False, "message": "旧密码和新密码均为必填"}), 400

    if not user.check_password(old_password):
        return jsonify({"success": False, "message": "旧密码不正确"}), 400

    if len(new_password) < 6:
        return jsonify({"success": False, "message": "新密码长度至少为 6 位"}), 400

    user.set_password(new_password)
    db.session.commit()

    return jsonify({"success": True, "message": "密码修改成功"}), 200


@auth_bp.route('/password/reset', methods=['POST'])
def reset_password_by_code():
    """
    忘记密码：通过手机+验证码重置密码（无需登录）
    前置：先调用 /api/code 获取短信验证码
    """
    data = request.get_json() or {}
    phone = data.get('phone')
    code = data.get('code')
    new_password = data.get('new_password')

    if not all([phone, code, new_password]):
        return jsonify({"success": False, "message": "手机号、验证码和新密码均为必填"}), 400

    try:
        auth_service.reset_password_with_code(phone, code, new_password)
        return jsonify({"success": True, "message": "密码重置成功，请使用新密码登录"}), 200
    except ValueError as e:
        return jsonify({"success": False, "message": str(e)}), 400
    except Exception as e:
        traceback.print_exc()
        return jsonify({"success": False, "message": "密码重置失败，请稍后重试"}), 500


@auth_bp.route('/account/delete', methods=['POST'])
def delete_account():
    """
    注销账号：需要密码 + 短信验证码（验证通过后软删除账户）
    前置：先调用 /api/code 给当前手机号发送验证码
    """
    user, error = _get_current_user()
    if error:
        msg, code = error
        return jsonify({"success": False, "message": msg}), code

    data = request.get_json() or {}
    password = data.get('password')
    code = data.get('code')

    if not password or not code:
        return jsonify({"success": False, "message": "密码和验证码均为必填"}), 400

    try:
        auth_service.delete_account_with_password_and_code(user, password, code)
        return jsonify({"success": True, "message": "账号已成功注销"}), 200
    except ValueError as e:
        return jsonify({"success": False, "message": str(e)}), 400
    except Exception as e:
        traceback.print_exc()
        return jsonify({"success": False, "message": "账号注销失败，请稍后重试"}), 500


@auth_bp.route('/phone/change', methods=['POST'])
def change_phone():
    """
    更换绑定手机号：需要登录 + 新手机号验证码验证
    流程：前端先对新手机号调用 /api/code，收到验证码后请求本接口
    """
    user, error = _get_current_user()
    if error:
        msg, code = error
        return jsonify({"success": False, "message": msg}), code

    data = request.get_json() or {}
    new_phone = data.get('new_phone')
    code = data.get('code')

    if not new_phone or not code:
        return jsonify({"success": False, "message": "新手机号和验证码均为必填"}), 400

    try:
        auth_service.change_phone_with_code(user, new_phone, code)
        return jsonify({"success": True, "message": "手机号更换成功", "data": {"phone_number": new_phone}}), 200
    except ValueError as e:
        return jsonify({"success": False, "message": str(e)}), 400
    except Exception as e:
        traceback.print_exc()
        return jsonify({"success": False, "message": "更换手机号失败，请稍后重试"}), 500
