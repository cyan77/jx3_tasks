import {test} from 'node:test';
import assert from 'node:assert/strict';
import {webcrypto} from 'node:crypto';
import {handle} from './worker.mjs';
globalThis.crypto ??= webcrypto;
const env = {ALLOWED_ORIGIN:'https://cyan77.github.io', PROXY_TOKEN:'t'.repeat(40)};
const headers = {Origin:env.ALLOWED_ORIGIN, Authorization:'Basic dXNlcjpwYXNz', 'X-Proxy-Token':env.PROXY_TOKEN};
const req = (method, path='/dav/JX3Tasks/a.json', extra={}) => new Request('https://proxy.example'+path, {method, headers:{...headers,...extra}});
for (const method of ['GET','HEAD','PUT','DELETE','MKCOL','PROPFIND']) {
  test(method+' forwards only fixed upstream and safe headers', async () => {
    let called = false;
    const result = await handle(req(method, undefined, {Cookie:'secret'}), env, async (url, init) => {
      called = true;
      assert.equal(url, 'https://dav.jianguoyun.com/dav/JX3Tasks/a.json');
      assert.equal(init.redirect,'manual'); assert.equal(init.cache,'no-store');
      assert.equal(init.headers.get('authorization'),headers.Authorization);
      assert.equal(init.headers.get('cookie'),null); assert.equal(init.headers.get('x-proxy-token'),null);
      return new Response(null,{status:method==='PROPFIND'?207:200,headers:{'Set-Cookie':'bad'}});
    });
    assert.ok(called); assert.equal(result.headers.get('set-cookie'),null);
    assert.match(result.headers.get('cache-control'),/no-store/);
    assert.equal(result.headers.get('access-control-allow-origin'),env.ALLOWED_ORIGIN);
  });
}
test('preflight requires no credentials and validates method and headers',async()=>{
  const r=await handle(new Request('https://p/dav/',{method:'OPTIONS',headers:{Origin:env.ALLOWED_ORIGIN,'Access-Control-Request-Method':'PROPFIND','Access-Control-Request-Headers':'authorization,depth,x-proxy-token,accept-charset'}}),env);
  assert.equal(r.status,204);
  assert.equal((await handle(req('OPTIONS', '/dav/', {'Access-Control-Request-Method':'POST'}),env)).status,405);
  assert.equal((await handle(req('OPTIONS', '/dav/', {'Access-Control-Request-Headers':'cookie'}),env)).status,403);
});
test('rejects missing secret, bad origin, auth and unsafe paths before fetch',async()=>{
  const never=()=>assert.fail('must not fetch');
  for(const [r,e,status] of [
    [req('GET'),{},503], [req('GET',undefined,{Origin:'https://evil.example'}),env,403],
    [req('GET',undefined,{'X-Proxy-Token':''}),env,403], [req('GET',undefined,{Authorization:'Bearer bad'}),env,401],
    [req('POST'),env,405], [req('GET','/other'),env,400], [req('GET','/dav/a?url=https://evil.example'),env,400],
    [req('GET','/dav/%252e%252e/a'),env,400], [req('GET','/dav/a%2fb%5cc'),env,400],
    [req('PROPFIND',undefined,{Depth:'infinity'}),env,400],
  ]) assert.equal((await handle(r,e,never)).status,status);
});
test('redirects and network failures cannot leak credentials',async()=>{
  assert.equal((await handle(req('GET'),env,async()=>new Response(null,{status:302,headers:{Location:'https://evil.example'}}))).status,502);
  assert.equal((await handle(req('GET'),env,async()=>{throw Error('sensitive');})).status,502);
});
test('upstream errors retain CORS and never cache',async()=>{
  for(const status of [401,403,404,409,500]) {
    const r=await handle(req('GET'),env,async()=>new Response(null,{status}));
    assert.equal(r.status,status); assert.equal(r.headers.get('access-control-allow-origin'),env.ALLOWED_ORIGIN);
    assert.match(r.headers.get('cache-control'),/no-store/);
  }
});
