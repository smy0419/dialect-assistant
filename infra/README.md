# CloudBase 与讯飞配置

## 1. 本地 mock

`server/.env.example` 默认使用：

- `PROVIDER_MODE=mock`
- `STATE_STORE=memory`
- 邀请码 `GUANGSHAN-TEST`

此模式不会访问讯飞或腾讯云，适合界面和接口联调。

## 2. 开通讯飞服务

在讯飞开放平台的同一应用下开通：

1. 方言大模型（短音频，202种方言）
2. 星火 Ultra HTTP API
3. 在线语音合成

将控制台密钥写入本地 `server/.env` 或 CloudBase 云函数环境变量，绝不能写入 Git：

```text
PROVIDER_MODE=xfyun
XF_ASR_APP_ID=...
XF_ASR_API_KEY=...
XF_ASR_API_SECRET=...
XF_SPARK_API_PASSWORD=...
XF_TTS_APP_ID=...
XF_TTS_API_KEY=...
XF_TTS_API_SECRET=...
XF_TTS_VOICE=xiaoyan
```

方言识别由 App 使用后端签发的短期 URL 直连讯飞，因此方言服务不要配置固定 IP 白名单。星火和 TTS 始终由后端调用。

## 3. 创建 CloudBase 环境

1. 在上海地域创建环境，建议命名 `dialect-assistant-beta`。
2. 启用文档数据库、云存储、HTTP 云函数和 HTTP 访问服务。
3. 创建 Node.js 20.19 HTTP 云函数，内存 512MB、超时 60秒、无预置并发。CloudBase 当前已将 20.19 设为默认/推荐运行时，且它能使用已修复安全问题的 Fastify 5。
4. 函数构建命令使用 `npm ci && npm run build`，启动命令使用 `npm start`，端口由 `PORT` 环境变量提供。
5. 配置 `STATE_STORE=cloudbase`、`CLOUDBASE_ENV_ID`、随机生成的 `DEVICE_TOKEN_SECRET` 和全部讯飞密钥。
6. 用默认 HTTPS 域名发布 `/health` 与 `/v1/*` 路由。

首次初始化集合：

```powershell
cd server
npm run admin -- init
npm run admin -- invite
```

第二条命令只打印一次明文邀请码，数据库仅保存其 SHA-256 摘要。

## 4. 运维

```powershell
npm run admin -- revoke <deviceId>
npm run admin -- usage <deviceId>
npm run admin -- cleanup-expired
```

将 `cleanup-expired` 配为每日定时任务，删除超过180天的贡献记录及音频。为腾讯云资源点和讯飞三项服务分别设置日/月费用告警。

日志禁止输出 Authorization、讯飞签名 URL、录音、识别文本或普通话文本。

### 依赖安全边界

`npm audit --omit=dev` 当前仍会报告 CloudBase 官方 Node SDK 3.18.3 内置的 Axios 0.27.2 和 `lodash.set`/`lodash.unset`。业务层已不接受用户提供的 URL、数据库字段路径或任意嵌套对象，因此当前入口不能直接触发这些已知问题。在对外扩大内测前仍必须：

1. 重新执行 `npm audit --omit=dev`；
2. 若 CloudBase 已发布移除旧依赖的 SDK，升级并重跑全部契约测试；
3. 不要在 CloudBase 适配层新增“客户端字段路径直传”或“客户端 URL 直传”功能。

## 5. 构建内测 APK

将 CloudBase HTTPS 地址传给 Flutter：

```powershell
cd mobile
flutter build apk --release --dart-define=API_BASE_URL=https://你的内测域名
```

当前仓库为了可构建性暂用 Android debug 签名。对外分发前必须创建私有 keystore，并通过未提交到 Git 的 `key.properties` 配置 release signing。

Windows 上如果项目绝对路径含中文，`jni` 的 CMake 构建可能找不到生成的 `.so`。可在构建期间临时用 `subst` 映射一个英文盘符，或将仓库放在全英文路径；映射构建时若 Kotlin 输出跨盘符增量缓存警告，它会自动回退到非增量编译。
