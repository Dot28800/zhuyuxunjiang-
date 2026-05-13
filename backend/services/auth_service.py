# backend/app/services/auth_service.py
# --- 已补全 _generate_default_username 方法的最终版本 ---

import random
import re
import string  # 导入 string 库
import jwt
import datetime
import json
from flask import current_app
from redis import Redis

from app.extensions import db
from app.models import User, get_beijing_time

from alibabacloud_dypnsapi20170525.client import Client as DypnsapiClient
from alibabacloud_tea_openapi import models as open_api_models
from alibabacloud_dypnsapi20170525 import models as dypnsapi_models


class AuthService:

    def _validate_phone(self, phone):
        if not re.match(r'^1[3-9]\d{9}$', phone):
            raise ValueError("手机号格式不正确，请输入有效的11位手机号")

    def _get_redis_client(self):
        return Redis.from_url(current_app.config['REDIS_URL'], decode_responses=True)

    def _create_aliyun_client(self):
        config = open_api_models.Config(
            access_key_id=current_app.config['ALIYUN_ACCESS_KEY_ID'],
            access_key_secret=current_app.config['ALIYUN_ACCESS_KEY_SECRET']
        )
        config.endpoint = 'dypnsapi.aliyuncs.com'
        return DypnsapiClient(config)

    def _verify_and_delete_code(self, phone, code):
        redis_client = self._get_redis_client()
        redis_key = f"verification_code:{phone}"
        stored_code = redis_client.get(redis_key)
        if not stored_code or stored_code != code:
            raise ValueError("验证码无效")
        redis_client.delete(redis_key)

    # --- 【已补全】生成唯一用户名的具体实现 ---
    def _generate_default_username(self):
        """
        辅助方法: 生成一个唯一的、临时的用户名。
        循环直到找到一个在数据库中不存在的名称为止。
        """
        while True:
            # 生成一个 'user_' 开头 + 8位随机字母数字的用户名
            random_chars = ''.join(random.choices(string.ascii_lowercase + string.digits, k=8))
            username = f"user_{random_chars}"
            # 查询数据库以确保生成的用户名是唯一的
            if not User.query.filter_by(username=username).first():
                return username

    def send_verification_code(self, phone):
        # ... 此方法保持不变 ...
        self._validate_phone(phone)
        code = ''.join(random.choices(string.digits, k=6))
        template_param = json.dumps({
            "code": code,
            "min": "30"
        })
        send_sms_request = dypnsapi_models.SendSmsVerifyCodeRequest(
            phone_number=phone,
            sign_name=current_app.config['SMS_SIGNATURE_NAME'],
            template_code=current_app.config['SMS_REGISTER_TEMPLATE_CODE'],
            template_param=template_param,
        )
        try:
            client = self._create_aliyun_client()
            response = client.send_sms_verify_code(send_sms_request)
            if response.body.code != 'OK':
                raise Exception(f"Aliyun API business error: {response.body.message}")
        except Exception as e:
            print(f"Error calling Aliyun send_sms_verify_code API: {e}")
            raise Exception("发送验证码失败:",str(e))
        redis_client = self._get_redis_client()
        redis_key = f"verification_code:{phone}"
        redis_client.set(redis_key, code, ex=300)
        return True

    def register_with_phone(self, phone, password, code):
        self._validate_phone(phone)  # ← 加这一行
        if len(password) < 6:  # ← 加密码长度校验
            raise ValueError("密码长度至少需要6位")
        self._verify_and_delete_code(phone, code)
        if User.query.filter_by(phone_number=phone).first():
            raise ValueError("该手机号已被注册，请直接登录")

        # 调用已补全的方法
        username = self._generate_default_username()
        new_user = User(phone_number=phone, username=username)
        new_user.set_password(password)
        db.session.add(new_user)
        db.session.commit()
        return self._generate_jwt(new_user.user_id),new_user.user_id

    def login_with_code(self, phone, code):
        self._verify_and_delete_code(phone, code)
        user = User.query.filter_by(phone_number=phone).first()
        if not user:
            raise ValueError("该手机号暂未注册，请您先进行注册然后登陆")
        user.last_login_at = get_beijing_time()
        db.session.commit()
        return self._generate_jwt(user.user_id),user.user_id

    def login_with_phone_password(self, phone, password):
        user = User.query.filter_by(phone_number=phone).first()
        if not user:
            user=User.query.filter_by(username=phone).first()
            if not user:
                raise ValueError("该用户不存在，请注意您是否输错了手机号/用户名")
        if not user.check_password(password):
            raise ValueError("密码错误，请您重新尝试")
        user.last_login_at = get_beijing_time()
        db.session.commit()
        return self._generate_jwt(user.user_id),user.user_id

    def reset_password_with_code(self, phone, code, new_password):
        """
        忘记密码：通过手机号 + 验证码重置密码
        """
        self._verify_and_delete_code(phone, code)
        user = User.query.filter_by(phone_number=phone).first()
        if not user:
            raise ValueError("该手机号尚未注册")
        if len(new_password) < 6:
            raise ValueError("新密码长度至少为 6 位")


        # 打印原密码哈希（用于验证是否修改）
        # print(f"原密码哈希：{user.password_hash}")
        user.set_password(new_password)
        # 打印新密码哈希
        # print(f"新密码哈希：{user.password_hash}")
        db.session.commit()
        # print("密码重置成功并提交事务")

    def delete_account_with_password_and_code(self, user, password, code):
        """
        注销账号：密码 + 短信验证码校验通过后，进行软删除
        """
        if not user.check_password(password):
            raise ValueError("密码错误")

        # 校验当前手机号的验证码
        self._verify_and_delete_code(user.phone_number, code)

        # 软删除：标记为无效，并打乱敏感信息，避免被重新占用
        user.is_active = False
        user.phone_number = f"deleted_{user.user_id}_{user.phone_number}"
        user.username = f"deleted_user_{user.user_id}"
        db.session.commit()

    def change_phone_with_code(self, user, new_phone, code):
        """
        更换绑定手机号：验证新手机号的验证码，并检查唯一性
        """
        # 1. 校验新手机号的验证码
        self._verify_and_delete_code(new_phone, code)

        # 2. 检查新手机号是否已经被其他账号占用
        exists = User.query.filter(
            User.phone_number == new_phone,
            User.user_id != user.user_id
        ).first()
        if exists:
            raise ValueError("该新手机号已被其他账号绑定，请更换一个")

        user.phone_number = new_phone
        db.session.commit()

    def _generate_jwt(self, user_id):
        payload = {
            'user_id': user_id,
            'exp': datetime.datetime.utcnow() + datetime.timedelta(hours=current_app.config['JWT_EXPIRATION_HOURS'])
        }

        token = jwt.encode(payload, current_app.config['SECRET_KEY'], algorithm="HS256")
        return token


auth_service = AuthService()
