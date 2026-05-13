import requests
import logging
from flask import current_app

logger = logging.getLogger(__name__)


class WeatherService:
    def __init__(self):
        # 专属域名 Host
        self.host = "p66hexyf9u.re.qweatherapi.com"
        # 实时天气路径
        self.weather_url = f"https://{self.host}/v7/weather/now"
        # 城市搜索路径 (GeoAPI)
        self.geo_url = f"https://{self.host}/geo/v2/city/lookup"

    def _get_city_name(self, lng, lat, api_key):
        """利用 GeoAPI 经纬度反查城市名称"""
        params = {
            "location": f"{lng},{lat}",
            "key": api_key,
            "number": 1  # 只需要最匹配的一个结果
        }
        try:
            res = requests.get(self.geo_url, params=params, timeout=5)
            if res.status_code == 200:
                data = res.json()
                if data.get("code") == "200" and data.get("location"):
                    loc = data["location"][0]
                    # 返回：上级城市 · 地区名 (例如：济南 · 历下)
                    return f"{loc['adm2']} · {loc['name']}"
        except Exception as e:
            logger.error(f"GeoAPI查询失败: {e}")
        return "未知地点"

    def get_weather_and_advice(self, lng, lat):
        api_key = current_app.config.get('HEFENG_WEATHER_KEY')

        # 1. 获取城市名
        city_name = self._get_city_name(lng, lat, api_key)

        # 2. 获取天气数据
        params = {
            "location": f"{lng},{lat}",
            "key": api_key,
            "unit": "m",
            "lang": "zh"
        }

        try:
            headers = {"User-Agent": "ZhuYuApp/1.0"}
            response = requests.get(self.weather_url, params=params, headers=headers, timeout=10)

            if response.status_code != 200:
                return {"success": False, "message": "气象服务器连接失败"}

            weather_data = response.json()

            if weather_data.get("code") == "200":
                now = weather_data.get("now", {})

                # 格式化经纬度，保留3位小数
                ln_val = float(lng)
                la_val = float(lat)

                # 经度方向 (E/W)
                ln_dir = "E" if ln_val >= 0 else "W"
                # 纬度方向 (N/S)
                la_dir = "N" if la_val >= 0 else "S"

                # 格式化显示，例如: 117.039°E, 36.664°N
                formatted_coords = f"{abs(ln_val):.3f}°{ln_dir}, {abs(la_val):.3f}°{la_dir}"

                return {
                    "success": True,
                    "data": {
                        "location": city_name,
                        "coords": formatted_coords,
                        "temp": now.get("temp", "0"),
                        "humidity": now.get("humidity", "0"),
                        "windDir": now.get("windDir", "未知"),
                        "windScale": now.get("windScale", "0"),
                        "windSpeed": now.get("windSpeed", "0"),
                        "condition": now.get("text", "未知"),
                        "advice": self._generate_construction_advice(now.get("temp"), now.get("humidity"),
                                                                     now.get("windScale"))
                    }
                }
        except Exception as e:
            logger.error(f"WeatherService崩溃: {str(e)}")
            return {"success": False, "message": "气象服务内部异常"}

    def _generate_construction_advice(self, temp, humidity, wind_scale):
        """专门为建筑巡检生成的建议算法"""
        try:
            t = float(temp)
            h = int(humidity)
            w = int(wind_scale)

            if w >= 6:
                return f"警报：当前风力达到{w}级，严禁高空吊装及塔吊作业，请检查围挡支撑。"
            if h > 85:
                return f"提醒：当前湿度为{h}%，不建议进行室内粉刷或油漆喷涂作业。"
            if t > 35:
                return f"高温：当前气温{t}℃，请注意一线工人防暑，避开日照最强时段作业。"
            return "当前气象条件良好，适合各项施工作业。"
        except:
            return "当前天气数据异常，请人工核实施工安全。"