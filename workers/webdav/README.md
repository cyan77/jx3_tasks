# 网页版坚果云同步服务

网页版内置同步服务地址。用户打开 GitHub Pages，在同步页填写网站维护者提供的**同步访问密码**，再填自己的坚果云账号和应用密码即可；不需要 Cloudflare 账号，不需要填写代理地址。每个人的 Basic Auth 由坚果云验证，只访问各自有权限的数据。Windows/macOS/Android 仍然直接连接 WebDAV，不需要同步访问密码。

## 网站维护者部署

需要 Node 22、npm、Cloudflare 账号和启用的 workers.dev 子域名。无需购买域名。

```
cd workers/webdav
npm install
npx wrangler login
npx wrangler deploy
npx wrangler secret put PROXY_TOKEN
```

`PROXY_TOKEN` 是同步访问密码的服务器端 secret（保留此名称兼容旧版本），至少 16 字符，建议随机生成 20 字符以上。不要写进代码、wrangler.toml、构建参数或日志；用户在同步页输入，浏览器以 `X-Proxy-Token` 头发送，Worker 校验后丢弃这个头。前端代码只内置公开服务地址，没有内置密码。轮换密码用 `wrangler secret put PROXY_TOKEN`，用户更新同步页的密码；旧版本配置保存的代理密钥会迁移为同步访问密码，旧代理地址不再使用。旧版若已自定义代理地址，升级网页版将改用本站服务。

官方 Wrangler OAuth 需要在浏览器单独同意；登录控制台不等于授权 CLI。若使用 API Token，部署目标账号至少需要 Workers Scripts Edit、Account Settings Read；自定义域名路由还需 Zone Workers Routes Edit，启用子域名可在控制台完成。不要提交任何 Cloudflare Token。部署时检查输出里有 IP_LIMITER 和 ACCOUNT_LIMITER 两个绑定，否则代理返回 503。

当前部署地址：`https://jx3-tasks-webdav.614420453.workers.dev/dav/`。换部署地址时更新 `lib/data/sync_service.dart` 的 `webSyncEndpoint` 和 CI 的 `PROXY_SMOKE_URL`，重新发布网页。默认只允许来源 `https://cyan77.github.io`；不允许通配符。同一 Origin 下的 GitHub Pages 项目无法通过 Origin 区分。若用户网络无法访问 workers.dev，需要维护者配置可访问的自定义域名；客户端无需注册 Cloudflare。

## 安全边界

Worker 必须校验独立访问密码，CORS 来源限制本身不是鉴权。固定上游为 `https://dav.jianguoyun.com/dav/`，不接受目标 URL 参数；只转发 Basic Authorization 及少量 WebDAV 请求头，不转发 Cookie、同步访问密码、Set-Cookie，不跟随或返回上游重定向。全程 HTTPS，请求和响应禁缓存，运行时日志默认关闭，异常消息不包含凭证。

允许 GET/HEAD/PROPFIND（Depth 0/1）/MKCOL/PUT/DELETE/OPTIONS；路径限制在 /dav/ 下，拒绝查询参数、反斜线、双重编码和越界路径；保留 /dav/ 使现有 webdav_client 的 PROPFIND 路径和自定义备份目录相容。

按 Cloudflare 提供的 CF-Connecting-IP 限制每 IP 120 次/分钟，再按账号哈希限制每账号 60 次/分钟；IP 检查在密码校验前执行。超限返回 429、Retry-After: 60，故障时拒绝转发；OPTIONS 不消耗同步配额。账号限流键只保存账号的 SHA-256 摘要，不含密码。Cloudflare Rate Limiting 计数在各边缘位置近似生效，不是严格的全球配额或 DDoS 防护；分布式滥用仍需额外 WAF/预算监控。两个 namespace_id 需避免与同账号其他服务共用。

同步服务运营者和 Cloudflare 可接触转发的坚果云应用密码。SharedPreferences/浏览器本地存储未加密，不要在公共设备保存；使用坚果云应用密码，不使用主密码。共享同步访问密码不授予任何人的坚果云权限，用户仍需自己的有效凭证。没有使用真实用户凭证做端到端验证。

## 验证

```
npm test
npx wrangler deploy --dry-run
PROXY_SMOKE_URL=https://你的服务/dav/ node live-smoke.mjs
```

仓库 Actions 验证 Worker 安全测试、部署打包和线上预检/无密码/错误来源/禁缓存。Flutter 验证：`flutter analyze --no-fatal-infos`、`flutter test`、`flutter build web --release --base-href /jx3_tasks/`。真实连接、上传、列表、下载、删除请用自己的测试账号和专用目录验证，不要用生产备份做破坏性测试。

Cloudflare 限流文档：https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/

## WebDAV 客户端兼容

webdav_client 首次请求不发送认证头，Worker 的 401 必须携带 WWW-Authenticate: Basic，且通过 Access-Control-Expose-Headers 暴露给浏览器，才能触发认证重试。

该库在下载和上传前会主动发送 OPTIONS。仅带 Access-Control-Request-Method 的 OPTIONS 是浏览器预检（返回 204）；不带该头的实际 OPTIONS 必须通过访问密码、IP 限流、Basic Auth 检查后转发，上游成功返回 200。预检也必须允许请求方法 OPTIONS。否则可能出现能列目录但不能恢复或上传的问题。
