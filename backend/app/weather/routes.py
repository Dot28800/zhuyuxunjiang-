from flask import Blueprint, request, jsonify
from services.weather_service import WeatherService

# 假设你已经定义了 assistant_bp，或者在这里新建一个
weather_bp = Blueprint('weather', __name__)
weather_service = WeatherService()


@weather_bp.route('/info', methods=['GET'])
def get_weather_info():
    """
    接收经纬度，返回实时天气与施工建议
    请求示例: /api/weather/info?lng=117.12&lat=36.66
    """
    lng = request.args.get('lng')
    lat = request.args.get('lat')

    if not lng or not lat:
        return jsonify({
            "success": False,
            "message": "位置参数缺失，请开启手机定位权限"
        }), 400

    result = weather_service.get_weather_and_advice(lng, lat)

    if result["success"]:
        return jsonify(result)
    else:
        return jsonify(result), 500