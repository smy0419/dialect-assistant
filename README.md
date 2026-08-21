# 方言助手

面向河南省信阳市光山县方言的 Android 内测应用。用户录制方言后，应用返回普通话文字和语音；首版不注册账号，使用一次性内测邀请码。

## 目录

- `mobile/`：Flutter Android 客户端
- `server/`：TypeScript + Fastify API
- `infra/`：腾讯 CloudBase 配置与部署说明

## 本地启动

后端默认使用 mock 服务，不需要任何云密钥：

```powershell
cd server
Copy-Item .env.example .env
npm install
npm run dev
```

默认邀请码为 `GUANGSHAN-TEST`。客户端 API 地址通过 `--dart-define` 指定：

```powershell
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:9000
```

Android 模拟器使用 `10.0.2.2` 访问宿主机；真机需替换为电脑局域网地址或 CloudBase HTTPS 地址。

真实讯飞与 CloudBase 配置见 [infra/README.md](infra/README.md)。严禁将密钥写入源码或提交到 Git。

