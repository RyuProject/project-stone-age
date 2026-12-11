import assert from 'node:assert/strict'
import worker from '../deploy/cloudflare/stoneage-login-sdk-bootstrap.mjs'

const originalFetch = globalThis.fetch
const originalCaches = globalThis.caches
const sourceHtml = [
  '<!doctype html><html><head>',
  '<script src="https://8bitgo.com/html5-api/8bitgo-game-sdk.js?v=account-login-2" referrerpolicy="no-referrer" defer></script>',
  '<script src="server_address.js"></script>',
  '<script src="index.js"></script>',
  '</head><body></body></html>',
].join('')
const sdkSource = 'window.EightBitGoGameSDK = { source: "8bitgo-game-sdk", version: 1, createLoginClient() {} }'
const cacheEntries = new Map()
const fetchCalls = []

try {
  globalThis.caches = {
    default: {
      async match(request) { return cacheEntries.get(request.url)?.clone() || null },
      async put(request, response) { cacheEntries.set(request.url, response.clone()) },
    },
  }
  globalThis.fetch = async (input, init) => {
    const url = String(input)
    fetchCalls.push({ url, init })
    if (url.startsWith('https://8bitgo-stone-age.pages.dev/')) {
      return new Response(sourceHtml, {
        status: 200,
        headers: {
          'Content-Type': 'text/html; charset=utf-8',
          'Content-Encoding': 'gzip',
          'Content-Length': '123',
          ETag: 'stale-etag',
          'Cache-Control': 'public, max-age=0, must-revalidate',
        },
      })
    }
    if (url === 'https://8bitgo.com/html5-api/8bitgo-game-sdk.js?v=account-login-3') {
      return new Response(sdkSource, {
        status: 200,
        headers: { 'Content-Type': 'application/javascript; charset=utf-8' },
      })
    }
    return new Response('not found', { status: 404 })
  }

  const request = new Request('https://stoneage.8bitgo.com/?server=wss%3A%2F%2Fstoneage-api.8bitgo.com')
  const response = await worker.fetch(request)
  const html = await response.text()

  assert.match(html, /data-8bitgo-game-sdk="1"/)
  assert.match(html, /createLoginClient/)
  assert.doesNotMatch(html, /https:\/\/8bitgo\.com\/html5-api\/8bitgo-game-sdk\.js/)
  assert.ok(html.indexOf('data-8bitgo-game-sdk') < html.indexOf('src="index.js"'))
  assert.deepEqual(fetchCalls.slice(0, 2).map(call => call.url), [
    'https://8bitgo-stone-age.pages.dev/?server=wss%3A%2F%2Fstoneage-api.8bitgo.com',
    'https://8bitgo.com/html5-api/8bitgo-game-sdk.js?v=account-login-3',
  ])
  assert.deepEqual(fetchCalls[0].init.headers, { Accept: 'text/html' })
  assert.deepEqual(fetchCalls[1].init.headers, { Accept: 'application/javascript' })
  assert.equal(response.headers.get('cache-control'), 'no-store')
  assert.equal(response.headers.get('cdn-cache-control'), 'no-store')
  assert.equal(response.headers.get('content-encoding'), null)
  assert.equal(response.headers.get('content-length'), null)
  assert.equal(response.headers.get('etag'), null)
  assert.equal(cacheEntries.size, 1)

  // 第二次开局仍重新取页面，但 SDK 已缓存在该 Cloudflare 边缘位置。
  await worker.fetch(request)
  assert.equal(fetchCalls.length, 3)

  let passedThrough
  globalThis.fetch = async (input) => {
    passedThrough = input
    return new Response('asset')
  }
  const assetRequest = new Request('https://stoneage.8bitgo.com/index.wasm')
  const assetResponse = await worker.fetch(assetRequest)
  assert.equal(passedThrough, assetRequest)
  assert.equal(await assetResponse.text(), 'asset')

  console.log('STONE AGE LOGIN SDK BOOTSTRAP: 0 failures')
} finally {
  globalThis.fetch = originalFetch
  if (originalCaches === undefined) delete globalThis.caches
  else globalThis.caches = originalCaches
}
