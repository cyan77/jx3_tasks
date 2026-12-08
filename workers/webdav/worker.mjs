const methods = ['OPTIONS', 'PROPFIND', 'MKCOL', 'PUT', 'DELETE', 'GET', 'HEAD'];
const allowedHeaders = ['authorization', 'content-type', 'depth', 'if-match', 'if-none-match', 'x-proxy-token', 'accept', 'accept-charset'];
const upstream = 'https://dav.jianguoyun.com';
async function equal(a, b) {
  const digest = async s => new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)));
  const [x, y] = await Promise.all([digest(a), digest(b)]);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}
export async function handle(request, env, send = fetch) {
  const url = new URL(request.url);
  const origin = request.headers.get('Origin');
  const headers = new Headers({'Cache-Control': 'no-store, private', 'Pragma': 'no-cache', 'Vary': 'Origin', 'X-Content-Type-Options': 'nosniff'});
  const reply = (status, body = null) => {
    // webdav_client starts without Authorization and retries Basic only after a challenge.
    if (status === 401) headers.set('WWW-Authenticate', 'Basic realm="Jianguoyun WebDAV"');
    return new Response(body, {status, headers});
  };
  if (!env.PROXY_TOKEN || env.PROXY_TOKEN.length < 16 || !env.ALLOWED_ORIGIN || !env.IP_LIMITER || !env.ACCOUNT_LIMITER) return reply(503);
  if (url.protocol !== 'https:' || origin !== env.ALLOWED_ORIGIN) return reply(403);
  headers.set('Access-Control-Allow-Origin', origin);
  headers.set('Access-Control-Expose-Headers', 'ETag, Last-Modified, Content-Type, DAV, Allow, Retry-After, WWW-Authenticate');
  if (!methods.includes(request.method)) return reply(405);
  // Same /dav/ prefix as upstream keeps PROPFIND href paths compatible with webdav_client.
  if (!url.pathname.startsWith('/dav/') || url.search || url.hash) return reply(400);
  try {
    const path = decodeURIComponent(url.pathname);
    if (/[\\\x00-\x1f\x7f%]/.test(path) || path.split('/').some(p => p === '.' || p === '..') || path.includes('//')) return reply(400);
  } catch { return reply(400); }
  if (request.method === 'OPTIONS' && request.headers.has('Access-Control-Request-Method')) {
    const method = request.headers.get('Access-Control-Request-Method');
    const requested = (request.headers.get('Access-Control-Request-Headers') || '').toLowerCase().split(',').map(s => s.trim()).filter(Boolean);
    if (!methods.includes(method)) return reply(405);
    if (requested.some(h => !allowedHeaders.includes(h))) return reply(403);
    headers.set('Access-Control-Allow-Methods', methods.join(', '));
    headers.set('Access-Control-Allow-Headers', allowedHeaders.join(', '));
    return reply(204);
  }
  // CF-Connecting-IP is supplied by Cloudflare; never trust X-Forwarded-For.
  const ip = request.headers.get('CF-Connecting-IP');
  if (!ip) return reply(403);
  try {
    if (!(await env.IP_LIMITER.limit({key: ip})).success) {
      headers.set('Retry-After', '60');
      return reply(429);
    }
  } catch { return reply(503); }
  const password = request.headers.get('X-Proxy-Token') || '';
  if (password.length > 512 || !await equal(password, env.PROXY_TOKEN)) return reply(403);
  const auth = request.headers.get('Authorization') || '';
  if (auth.length > 4096 || !/^Basic [A-Za-z0-9+/]+={0,2}$/.test(auth)) return reply(401);
  let account;
  try {
    const decoded = atob(auth.slice(6));
    const colon = decoded.indexOf(':');
    if (colon <= 0 || colon === decoded.length - 1) return reply(401);
    account = decoded.slice(0, colon).trim().toLowerCase();
    if (!account) return reply(401);
  } catch { return reply(401); }
  // Hash the account name; do not store account names or passwords in rate-limit keys.
  const accountKey = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(account))), b => b.toString(16).padStart(2, '0')).join('');
  try {
    if (!(await env.ACCOUNT_LIMITER.limit({key: accountKey})).success) {
      headers.set('Retry-After', '60');
      return reply(429);
    }
  } catch { return reply(503); }
  if (request.method === 'PROPFIND' && !['0', '1'].includes(request.headers.get('Depth') || '1')) return reply(400);
  const outgoing = new Headers({'Authorization': auth, 'Cache-Control': 'no-store'});
  for (const name of ['content-type', 'depth', 'if-match', 'if-none-match']) {
    if (request.headers.has(name)) outgoing.set(name, request.headers.get(name));
  }
  if (request.method === 'PROPFIND' && !outgoing.has('Depth')) outgoing.set('Depth', '1');
  try {
    const response = await send(upstream + url.pathname, {
      method: request.method, headers: outgoing,
      body: ['GET', 'HEAD'].includes(request.method) ? undefined : request.body,
      redirect: 'manual', cache: 'no-store', signal: AbortSignal.timeout(30000),
    });
    if (response.status >= 300 && response.status < 400) { await response.body?.cancel(); return reply(502); }
    for (const name of ['content-type', 'etag', 'last-modified', 'dav', 'allow']) {
      if (response.headers.has(name)) headers.set(name, response.headers.get(name));
    }
    if (response.status === 401) headers.set('WWW-Authenticate', 'Basic realm="Jianguoyun WebDAV"');
    return new Response(response.body, {status: response.status, headers});
  } catch { return reply(502); }
}
export default {fetch: (request, env) => handle(request, env)};
