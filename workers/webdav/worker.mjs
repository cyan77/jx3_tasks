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
  const reply = (status, body = null) => new Response(body, {status, headers});
  if (!env.PROXY_TOKEN || env.PROXY_TOKEN.length < 32 || !env.ALLOWED_ORIGIN) return reply(503);
  if (url.protocol !== 'https:' || origin !== env.ALLOWED_ORIGIN) return reply(403);
  headers.set('Access-Control-Allow-Origin', origin);
  headers.set('Access-Control-Expose-Headers', 'ETag, Last-Modified, Content-Type, DAV, Allow');
  if (!methods.includes(request.method)) return reply(405);
  // Same /dav/ prefix as upstream keeps PROPFIND href paths compatible with webdav_client.
  if (!url.pathname.startsWith('/dav/') || url.search || url.hash) return reply(400);
  try {
    const path = decodeURIComponent(url.pathname);
    if (/[\\\x00-\x1f\x7f%]/.test(path) || path.split('/').some(p => p === '.' || p === '..') || path.includes('//')) return reply(400);
  } catch { return reply(400); }
  if (request.method === 'OPTIONS') {
    const method = request.headers.get('Access-Control-Request-Method');
    const requested = (request.headers.get('Access-Control-Request-Headers') || '').toLowerCase().split(',').map(s => s.trim()).filter(Boolean);
    if (method && (!methods.includes(method) || method === 'OPTIONS')) return reply(405);
    if (requested.some(h => !allowedHeaders.includes(h))) return reply(403);
    headers.set('Access-Control-Allow-Methods', methods.join(', '));
    headers.set('Access-Control-Allow-Headers', allowedHeaders.join(', '));
    return reply(204);
  }
  if (!await equal(request.headers.get('X-Proxy-Token') || '', env.PROXY_TOKEN)) return reply(403);
  const auth = request.headers.get('Authorization') || '';
  if (!/^Basic [A-Za-z0-9+/]+={0,2}$/.test(auth)) return reply(401);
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
      redirect: 'manual', cache: 'no-store',
    });
    if (response.status >= 300 && response.status < 400) { await response.body?.cancel(); return reply(502); }
    for (const name of ['content-type', 'etag', 'last-modified', 'dav', 'allow']) {
      if (response.headers.has(name)) headers.set(name, response.headers.get(name));
    }
    return new Response(response.body, {status: response.status, headers});
  } catch { return reply(502); }
}
export default {fetch: (request, env) => handle(request, env)};
