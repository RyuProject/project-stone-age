import assert from 'node:assert/strict'
import worker from '../deploy/cloudflare/stoneage-login-sdk-bootstrap.mjs'

const originalFetch = globalThis.fetch
let capturedRequest
const sourceHtml = '<script src="https://8bitgo.com/html5-api/8bitgo-game-sdk.js?v=account-login-2" referrerpolicy="no-referrer" defer></script>'

try {
  globalThis.fetch = async (input, init) => {
    capturedRequest = { url: String(input), init }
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

  const request = new Request('https://stoneage.8bitgo.com/?server=wss%3A%2F%2Fstoneage-api.8bitgo.com')
  const response = await worker.fetch(request)
  const html = await response.text()

  assert.match(html, /8bitgo-game-sdk\.js\?v=account-login-3/)
  assert.doesNotMatch(html, /8bitgo-game-sdk\.js\?v=account-login-2/)
  assert.doesNotMatch(html, /8bitgo-game-sdk\.js\?v=account-login-3[^>]*\sdefer(?:\s|>)/)
  assert.equal(capturedRequest.url, 'https://8bitgo-stone-age.pages.dev/?server=wss%3A%2F%2Fstoneage-api.8bitgo.com')
  assert.deepEqual(capturedRequest.init.headers, { Accept: 'text/html' })
  assert.equal(response.headers.get('cache-control'), 'no-store')
  assert.equal(response.headers.get('cdn-cache-control'), 'no-store')
  assert.equal(response.headers.get('content-encoding'), null)
  assert.equal(response.headers.get('content-length'), null)
  assert.equal(response.headers.get('etag'), null)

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
}
