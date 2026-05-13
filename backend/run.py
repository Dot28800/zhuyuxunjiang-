from app import create_app

app = create_app()

if __name__ == '__main__':
    # 【新增】打印所有已注册的路由映射
    print("="*50)
    print("当前后端注册的所有路由接口如下：")
    for rule in app.url_map.iter_rules():
        # 打印：接口路径  |  对应的函数名  |  支持的方法 (GET/POST等)
        print(f"路径: {rule.rule:40} | 方法: {rule.methods} | 函数: {rule.endpoint}")
    print("="*50)

    # 监听所有网络接口，这样外部设备（如手机）才能访问
    app.run(host='0.0.0.0', port=5000, debug=True,use_reloader=True)