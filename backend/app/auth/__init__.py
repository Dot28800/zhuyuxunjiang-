from flask import Blueprint

# 移除 url_prefix='/auth'，让路由直接挂在 /api 下
auth_bp = Blueprint('auth', __name__)

from . import routes
