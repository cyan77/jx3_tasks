// Uses no real credentials or proxy secret. Set URL explicitly to avoid probing arbitrary defaults.
import assert from 'node:assert/strict';
const url = process.env.PROXY_SMOKE_URL;
assert.ok(url?.startsWith('https://'), 'PROXY_SMOKE_URL is required');
const origin = 'https://cyan77.github.io';
for (const [name, method, headers, status] of [
  ['preflight', 'OPTIONS', {Origin:origin, 'Access-Control-Request-Method':'PROPFIND', 'Access-Control-Request-Headers':'authorization,content-type,depth,x-proxy-token,accept-charset'}, 204],
  ['OPTIONS preflight', 'OPTIONS', {Origin:origin, 'Access-Control-Request-Method':'OPTIONS', 'Access-Control-Request-Headers':'authorization,content-type,x-proxy-token'}, 204],
  ['missing key', 'GET', {Origin:origin}, 403],
  ['wrong origin', 'GET', {Origin:'https://evil.example'}, 403],
]) {
  const response = await fetch(url,{method,headers,redirect:'manual',signal:AbortSignal.timeout(30000)});
  assert.equal(response.status,status,name);
  assert.match(response.headers.get('cache-control') || '',/no-store/,name);
  assert.equal(response.headers.get('access-control-allow-origin'),name==='wrong origin'?null:origin,name);
  console.log(`${name}: ${status} PASS`);
  await response.body?.cancel();
}
