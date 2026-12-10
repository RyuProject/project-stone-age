(() => {
  'use strict'
  const query = new URLSearchParams(window.location.search)
  const message = {
    source: '8bitgo-oauth-callback',
    state: query.get('state') || '',
    code: query.get('code') || '',
    error: query.get('error') || '',
    error_description: query.get('error_description') || '',
  }
  const finish = (text) => {
    document.body.textContent = text
    window.setTimeout(() => window.close(), 80)
  }
  if (!/^[A-Za-z0-9_-]{43}$/.test(message.state)) {
    finish('登录回调无效，请回到游戏重试。')
    return
  }
  try {
    if (typeof BroadcastChannel !== 'function') throw new Error('浏览器不支持登录回调')
    const channel = new BroadcastChannel(`8bitgo-oauth-${message.state}`)
    channel.postMessage(message)
    document.body.textContent = message.error ? '登录未完成，请回到游戏重试。' : '登录成功，可以关闭此窗口。'
    window.setTimeout(() => {
      channel.close()
      window.close()
    }, 300)
  } catch {
    finish('无法返回游戏，请关闭此窗口后重试。')
  }
})()
