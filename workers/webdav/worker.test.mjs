import {test} from 'node:test';
import assert from 'node:assert/strict';
import {webcrypto} from 'node:crypto';
import {handle} from './worker.mjs';
globalThis.crypto ??= webcrypto;
const env = {ALLOWED_ORIGIN:'https://cyan77.github.io', PROXY_TOKEN:'t'.repeat(40), IP_LIMITER:{limit:async()=>({success:true})}, ACCOUNT_LIMITER:{limit:async()=>({success:true})}};
const headers = {Origin:env.ALLOWED_ORIGIN, Authorization:'Basic dXNlcjpwYXNz', 'X-Proxy-Token':env.PROXY_TOKEN, 'CF-Connecting-IP':'192.0.2.1'};
const req = (method, path='/dav/JX3Tasks/a.json', extra={}) => new Request('https://proxy.example'+path, {method, headers:{...headers,...extra}});
for (const method of ['GET','HEAD','PUT','DELETE','MKCOL','PROPFIND','OPTIONS']) {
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
  assert.equal((await handle(req('OPTIONS', '/dav/', {'Access-Control-Request-Method':'GET','Access-Control-Request-Headers':'cookie'}),env)).status,403);
});
test('rejects missing config, secret, bad origin, auth and unsafe paths before fetch',async()=>{
  const never=()=>assert.fail('must not fetch');
  for(const [r,e,status] of [
    [req('GET'),{},503], [req('GET',undefined,{Origin:'https://evil.example'}),env,403],
    [req('GET',undefined,{'X-Proxy-Token':''}),env,403], [req('GET',undefined,{Authorization:'Bearer bad'}),env,401],
    [req('GET',undefined,{'CF-Connecting-IP':''}),env,403], [req('GET',undefined,{Authorization:'Basic bm9jb2xvbg=='}),env,401], [req('POST'),env,405], [req('GET','/other'),env,400], [req('GET','/dav/a?url=https://evil.example'),env,400],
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

test('limits IP before password check, never forwards an exceeded request',async()=>{
  let accountCalls=0;
  const limited={...env,IP_LIMITER:{limit:async({key})=>{assert.equal(key,'192.0.2.1');return {success:false};}},ACCOUNT_LIMITER:{limit:async()=>{accountCalls++;return {success:true};}}};
  const r=await handle(req('PUT'),limited,()=>assert.fail('must not forward'));
  assert.equal(r.status,429); assert.equal(r.headers.get('retry-after'),'60');
  assert.equal(r.headers.get('access-control-allow-origin'),env.ALLOWED_ORIGIN);
  assert.equal(accountCalls,0);
});
test('account limiter keys do not contain credentials or change with password',async()=>{
  const keys=[];
  const limited={...env,ACCOUNT_LIMITER:{limit:async({key})=>{keys.push(key);return {success:false};}}};
  for(const password of ['one','two']) {
    const r=await handle(req('GET',undefined,{Authorization:'Basic '+btoa('user:'+password)}),limited,()=>assert.fail('must not forward'));
    assert.equal(r.status,429);
  }
  assert.equal(keys[0],keys[1]); assert.match(keys[0],/^[a-f0-9]{64}$/);
});
test('missing limiter or limiter error fails closed',async()=>{
  for (const config of [{...env,IP_LIMITER:undefined},{...env,IP_LIMITER:{limit:async()=>{throw Error('unavailable');}}}]) {
    assert.equal((await handle(req('GET'),config,()=>assert.fail('must not forward'))).status,503);
  }
});
test('preflight does not require or spend a password/IP/account allowance',async()=>{
  const never={limit:async()=>assert.fail('preflight must not call limiter')};
  const r=await handle(req('OPTIONS',undefined,{'Access-Control-Request-Method':'OPTIONS'}),{...env,IP_LIMITER:never,ACCOUNT_LIMITER:never},()=>assert.fail('must not forward'));
  assert.equal(r.status,204);
});

test('initial unauthenticated DAV request advertises a browser-readable Basic challenge', async()=>{
  const r=await handle(req('PROPFIND',undefined,{Authorization:''}),env,()=>assert.fail('initial request must not reach upstream'));
  assert.equal(r.status,401);
  assert.match(r.headers.get('www-authenticate'),/^Basic /);
  assert.match(r.headers.get('access-control-expose-headers'),/WWW-Authenticate/i);
  assert.equal(r.headers.get('access-control-allow-origin'),env.ALLOWED_ORIGIN);
});
test('upstream authentication rejection also preserves Basic retry challenge',async()=>{
  const r=await handle(req('PROPFIND'),env,async()=>new Response(null,{status:401}));
  assert.equal(r.status,401);
  assert.match(r.headers.get('www-authenticate'),/^Basic /);
  assert.match(r.headers.get('access-control-expose-headers'),/WWW-Authenticate/i);
});

test('browser can preflight actual OPTIONS before backup download',async()=>{
  const r=await handle(new Request('https://p/dav/JX3Tasks/backup.json',{method:'OPTIONS',headers:{Origin:env.ALLOWED_ORIGIN,'Access-Control-Request-Method':'OPTIONS','Access-Control-Request-Headers':'authorization,content-type,x-proxy-token'}}),env,()=>assert.fail('preflight must not reach upstream'));
  assert.equal(r.status,204);
  assert.match(r.headers.get('access-control-allow-methods'),/OPTIONS/);
});
test('real OPTIONS is authenticated and forwarded rather than answered as preflight',async()=>{
  assert.equal((await handle(req('OPTIONS',undefined,{Authorization:''}),env,()=>assert.fail('no auth'))).status,401);
  assert.equal((await handle(req('OPTIONS',undefined,{'X-Proxy-Token':''}),env,()=>assert.fail('no access password'))).status,403);
  let seen=false;
  const r=await handle(req('OPTIONS'),env,async(url,init)=>{seen=true;assert.equal(init.method,'OPTIONS');return new Response(null,{status:200});});
  assert.ok(seen);assert.equal(r.status,200);
});
