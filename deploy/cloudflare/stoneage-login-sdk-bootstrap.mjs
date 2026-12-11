const PAGES_ORIGIN = 'https://8bitgo-stone-age.pages.dev'
const SDK_SOURCE_URL = 'https://8bitgo.com/html5-api/8bitgo-game-sdk.js?v=account-login-3'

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

async function fetchGameSdk() {
  const cache = globalThis.caches?.default
  const cacheKey = new Request(SDK_SOURCE_URL)
  if (cache) {
    try {
      const cached = await cache.match(cacheKey)
      if (cached) return cached.text()
    } catch {
      // 边缘缓存不可用时仍从官方静态地址取脚本，不能因此拦住游戏页。
    }
  }

  const upstream = await fetch(SDK_SOURCE_URL, { headers: { Accept: 'application/javascript' } })
  const contentType = upstream.headers.get('content-type') || ''
  if (!upstream.ok || !/(?:java|ecma)script/i.test(contentType)) {
    throw new Error(`8BitGo game SDK returned HTTP ${upstream.status} with ${contentType || 'no content type'}`)
  }
  const source = await upstream.text()
  // 登录必须拿到带 PKCE 客户端的 SDK；旧版脚本不能当成登录成功。
  if (!source.includes('EightBitGoGameSDK') || !source.includes('createLoginClient')) {
    throw new Error('8BitGo game SDK does not include the account login client')
  }

  if (cache) {
    try {
      await cache.put(cacheKey, new Response(source, {
        headers: { 'Content-Type': contentType, 'Cache-Control': 'public, max-age=86400' },
      }))
    } catch {
      // 缓存写入失败只影响下次速度，不影响这次开局。
    }
  }
  return source
}

function inlineGameSdk(html, source) {
  const nonce = html.match(/<script\b[^>]*\bnonce=(["'])([^"']+)\1/i)?.[2] || ''
  const nonceAttr = /^[A-Za-z0-9+/_=-]+$/.test(nonce) ? ` nonce="${nonce}"` : ''
  const safeSource = source.replace(/<\/script/gi, '<\\/script')
  const inlineTag = `<script${nonceAttr} data-8bitgo-game-sdk="1">${safeSource}</script>`
  const sdkTag = /<script\b(?=[^>]*\bsrc=["']https:\/\/8bitgo\.com\/html5-api\/8bitgo-game-sdk\.js(?:\?[^"']*)?["'])[^>]*>\s*<\/script>/i
  const replaced = html.replace(sdkTag, inlineTag)
  if (replaced !== html) return replaced

  // Pages 更新模板时若忘了加 SDK 标签，也要在 Godot 入口前恢复它，避免只剩无法登录的按钮。
  const gameTag = /<script\b(?=[^>]*\bsrc=["'](?:\/)?index\.js(?:\?[^"']*)?["'])[^>]*>\s*<\/script>/i
  return html.replace(gameTag, `${inlineTag}$&`)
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
    let rewritten = html
    try {
      const sdkSource = await fetchGameSdk()
      rewritten = inlineGameSdk(html, sdkSource)
    } catch (error) {
      // 登录 SDK 失败时保留游戏本体可玩，并留下清楚的原因供后续诊断。
      console.error('[Stone Age] 8BitGo 登录 SDK 加载失败', error)
    }
    return new Response(rewritten, {
      status: upstream.status,
      headers: uncachedHeaders(upstream),
    })
  },
}
