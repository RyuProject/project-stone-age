const PAGES_ORIGIN = 'https://8bitgo-stone-age.pages.dev'
const OLD_SDK_URL = 'https://8bitgo.com/html5-api/8bitgo-game-sdk.js?v=account-login-2'
const NEW_SDK_URL = 'https://8bitgo.com/html5-api/8bitgo-game-sdk.js?v=account-login-3'

async function fetchPage(request) {
  const incoming = new URL(request.url)
  const target = new URL(incoming.pathname + incoming.search, PAGES_ORIGIN)
  return fetch(target.toString(), {
    method: request.method,
    headers: { Accept: request.headers.get('Accept') || 'text/html' },
  })
}

function uncachedHeaders(response) {
  const headers = new Headers(response.headers)
  for (const name of ['content-encoding', 'content-length', 'etag', 'last-modified', 'age', 'cf-cache-status', 'cf-ray']) {
    headers.delete(name)
  }
  // 登录 SDK 使用一年 immutable 缓存，页面换版本号后必须立即重新读取 HTML。
  headers.set('Cache-Control', 'no-store')
  headers.set('CDN-Cache-Control', 'no-store')
  return headers
}

export default {
  async fetch(request) {
    const url = new URL(request.url)
    // 路由需包含通配符才能匹配带查询串的首页，因此非首页请求必须原样回源。
    if (url.hostname !== 'stoneage.8bitgo.com' || url.pathname !== '/') {
      return fetch(request)
    }
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return fetch(request)
    }

    const upstream = await fetchPage(request)
    if (!upstream.ok || !upstream.headers.get('content-type')?.includes('text/html')) {
      return new Response(upstream.body, {
        status: upstream.status,
        headers: uncachedHeaders(upstream),
      })
    }
    if (request.method === 'HEAD') {
      return new Response(null, { status: upstream.status, headers: uncachedHeaders(upstream) })
    }

    const html = await upstream.text()
    const rewritten = html
      .replaceAll(OLD_SDK_URL, NEW_SDK_URL)
      // 登录 SDK 必须先于游戏脚本完成初始化，避免玩家在 defer 请求结束前点击登录。
      .replace(/(<script\b[^>]*\bsrc=["']https:\/\/8bitgo\.com\/html5-api\/8bitgo-game-sdk\.js\?v=account-login-3["'][^>]*)\s+defer(?=[\s>])/i, '$1')
    return new Response(rewritten, {
      status: upstream.status,
      headers: uncachedHeaders(upstream),
    })
  },
}
