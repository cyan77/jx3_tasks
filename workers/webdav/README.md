# 坚果云 WebDAV Worker

仅网页版使用代理；Windows/macOS/Android 保持原地址直连。上游固定为 `https://dav.jianguoyun.com/dav/`，不能通过参数指定目标。代理保留 `/dav/` 前缀，使 PROPFIND 返回的 href 与 webdav_client 相容。

## 部署

需要 Node 22、npm、Cloudflare 账号和已启用的 workers.dev 子域名，无需购买域名。

```
cd workers/webdav
npm install
npx wrangler login
npx wrangler deploy
npx wrangler secret put PROXY_TOKEN
```

`login` 在浏览器请求 Cloudflare 官方 OAuth 授权；控制台登录本身不代表 CLI 已授权。若使用 API Token，最小范围为目标账号的 Workers Scripts Edit 和 Account Settings Read（启用子域名需要额外权限或在控制台操作）；自定义域名路由还需对应 Zone 的 Workers Routes Edit。不要将 Token 提交仓库。

为 `PROXY_TOKEN` 输入随机生成的至少 32 字符密钥（建议 32 个随机字节的十六进制表示）。该密钥不是坚果云密码。secret 未设置时所有请求返回 503，部署后才能访问。不要把 secret 放进 wrangler.toml、日志或 GitHub。默认仅允许 `https://cyan77.github.io`；本地开发使用独立 Worker 并修改 ALLOWED_ORIGIN，禁止通配符。Origin 没有 URL 路径，因此不能区分同一 GitHub Pages 域名下不同项目。

网页版同步设置：保留坚果云地址 `https://dav.jianguoyun.com/dav/`；新增代理地址填写 `https://<worker>.<子域名>.workers.dev/dav/`，访问密钥与 secret 相同；账号、坚果云应用密码和备份路径保持原值。旧配置可继续加载，网页首次同步前需补填代理设置。桌面和移动端忽略代理配置。

## 安全与边界

来源验证之外必须验证独立密钥；Origin 可被非浏览器伪造，CORS 本身不是鉴权。只转发 Basic Authorization 和少量 WebDAV 请求头，不转发 Cookie 或代理密钥；不跟随或向浏览器返回上游重定向，不返回 Set-Cookie，不记录凭证或请求内容；所有响应和上游请求禁缓存。运行时日志默认关闭。只部署自己信任的 Worker，代理运营者和 Cloudflare 可接触转发的应用密码。客户端配置沿用 SharedPreferences，浏览器本地存储不加密；不要在公共设备保存，勿使用坚果云主密码。

只支持 GET/HEAD/PROPFIND（Depth 0/1）/MKCOL/PUT/DELETE/OPTIONS。路径只接受 /dav/ 下资源，拒绝查询参数、双重编码及反斜线。访问密钥授权访问该坚果云账号可用的 DAV 路径，请勿分享。密钥泄露时用 `wrangler secret put PROXY_TOKEN` 轮换并更新浏览器配置。生产使用可额外配置 Cloudflare 限流；此实现没有跨请求速率限制或内容大小配额。

## 验证

```
npm test
npx wrangler deploy --dry-run
```

Flutter：`flutter analyze --no-fatal-infos`、`flutter test`、`flutter build web --release --base-href /jx3_tasks/`。仓库 Actions 验证 Flutter 与代理测试。上线后用专用测试目录进行连接、上传、列表、下载、删除验证；不要用生产备份做破坏性测试。离线测试不代表已完成真实坚果云连接测试。
