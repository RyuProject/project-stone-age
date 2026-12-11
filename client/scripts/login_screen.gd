extends CenterContainer
## 多角色服务的唯一登录入口使用 8BitGo OAuth；本地单机游戏不会创建这个登录框。
var world: Node
var link
var panel: PanelContainer
var note: Label
var error: Label
var oauth_button: Button
var oauth_provider: Dictionary = {}
var oauth_ready := false
var _web_auth_callback
var busy := false
## 登录成功后交给 GameRemote 继续打开世界。
var last_login: Dictionary = {}

func configure(owner: Node, target_link) -> void:
	world = owner
	link = target_link

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 覆盖引擎默认字体，避免没有系统字体的网页导出缺少中文字符。
	theme = Theme.new()
	theme.default_font = load("res://assets/fonts/NotoSansSC.ttf")
	hide()
	panel = PanelContainer.new()
	panel.name = "LoginPanel"
	panel.add_theme_stylebox_override("panel",world.box(Color("18211f"),Color("9d8354")))
	panel.custom_minimum_size = Vector2(380,0)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	panel.add_child(column)
	column.add_child(world.text("登录石器时代",20))
	note = world.text("正在检查 8BitGo 登录配置…",14)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 360
	column.add_child(note)
	oauth_button = world.button("8BitGo 邮箱验证码登录",submit_8bitgo)
	oauth_button.name = "Login8BitGoButton"
	column.add_child(oauth_button)
	error = world.text("",14)
	error.name = "LoginError"
	error.add_theme_color_override("font_color",Color("ff8a70"))
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error.custom_minimum_size.x = 360
	column.add_child(error)

## 服务端 hello 携带可公开的 AppID 与回调；密钥始终只留在服务端。
func open(info: Dictionary) -> void:
	busy = false
	var provider = info.get("login_provider",{})
	oauth_provider = provider if provider is Dictionary else {}
	var web_client := OS.has_feature("web")
	var secure_game_socket := str(game_remote_url()).begins_with("wss://")
	var provider_ready := not str(oauth_provider.get("client_id","")).is_empty() and not str(oauth_provider.get("redirect_uri","")).is_empty()
	oauth_ready = web_client and secure_game_socket and provider_ready
	oauth_button.disabled = not oauth_ready
	if not web_client:
		note.text = "8BitGo 邮箱验证码登录仅支持 HTTPS 网页版，请从 8BitGo 游戏页面打开。"
	elif not secure_game_socket:
		note.text = "当前游戏连接未使用 WSS 加密。出于安全考虑，已阻止登录；请联系管理员修复加密连接。"
	elif not provider_ready:
		note.text = "服务器缺少或未正确配置 8BitGo AppID / AppKey，请联系管理员。"
	else:
		note.text = "点击后填写 8BitGo 账号邮箱、接收并输入验证码；首次登录确认授权后会自动创建并绑定游戏角色。"
	error.text = str(info.get("reason",info.get("auth_error","")))
	_refresh()
	show()
	if oauth_ready:oauth_button.grab_focus()

func _refresh() -> void:
	oauth_button.disabled = busy or not oauth_ready

func submit_8bitgo() -> void:
	if busy:return
	if not OS.has_feature("web"):
		error.text = "8BitGo 邮箱验证码登录仅支持 HTTPS 网页版。"
		return
	if not str(game_remote_url()).begins_with("wss://"):
		error.text = "当前游戏连接不是 WSS 加密连接，已阻止发送登录凭据。"
		return
	var expected_redirect := str(JavaScriptBridge.eval("window.location.origin + '/8bitgo-oauth-callback.html'",true))
	var client_id := str(oauth_provider.get("client_id",""))
	var redirect_uri := str(oauth_provider.get("redirect_uri",""))
	if client_id.is_empty() or redirect_uri!=expected_redirect:
		error.text = "8BitGo 登录配置缺失或回调地址不匹配，请联系管理员。"
		return
	_web_auth_callback = JavaScriptBridge.create_callback(_on_8bitgo_login)
	JavaScriptBridge.get_interface("window").stoneAge8BitGoLoginDone = _web_auth_callback
	var options := JSON.stringify({"clientId":client_id,"redirectUri":redirect_uri})
	var js := """
		(async function () {
			try {
				const sdk = await (async function waitForSdk() {
					const deadline = Date.now() + 5000;
					while (!window.EightBitGoGameSDK || typeof window.EightBitGoGameSDK.createLoginClient !== 'function') {
						if (Date.now() >= deadline) throw new Error('8BitGo 登录 SDK 未加载，请刷新游戏后重试');
						await new Promise(resolve => setTimeout(resolve, 100));
					}
					return window.EightBitGoGameSDK;
				})();
				const result = await sdk.createLoginClient(%s).login();
				window.stoneAge8BitGoLoginDone(JSON.stringify({ok:true,code:result.code,verifier:result.codeVerifier}));
			} catch (error) {
				window.stoneAge8BitGoLoginDone(JSON.stringify({ok:false,error:String(error && error.message || error)}));
			}
		})();
	""" % options
	busy = true
	error.text = "正在打开 8BitGo 登录…"
	_refresh()
	JavaScriptBridge.eval(js)

func game_remote_url() -> String:
	return str(world.get("remote_url")) if is_instance_valid(world) else ""

func _on_8bitgo_login(arguments: Array) -> void:
	# 登录失败也要释放 JavaScriptBridge 回调，避免重试时旧闭包一直挂在页面全局。
	JavaScriptBridge.get_interface("window").stoneAge8BitGoLoginDone = null
	_web_auth_callback = null
	if arguments.is_empty():
		busy = false
		error.text = "8BitGo 登录没有返回结果。"
		_refresh()
		return
	var result = JSON.parse_string(str(arguments[0]))
	if not result is Dictionary or not bool(result.get("ok",false)):
		busy = false
		error.text = str(result.get("error","8BitGo 登录失败。")) if result is Dictionary else "8BitGo 登录没有返回有效结果。"
		_refresh()
		return
	var code := str(result.get("code",""))
	var verifier := str(result.get("verifier",""))
	if code.is_empty() or verifier.is_empty():
		busy = false
		error.text = "8BitGo 登录授权不完整，请重试。"
		_refresh()
		return
	link.login({"type":"login_8bitgo","code":code,"code_verifier":verifier},_on_reply)

func _on_reply(reply: Dictionary) -> void:
	busy = false
	if bool(reply.get("ok",false)) and reply.has("snapshot"):
		last_login = reply
		error.text = ""
		hide()
		return
	error.text = "未连接服务器，请稍候重试。" if str(reply.get("reason",""))=="offline" else str(reply.get("reason","登录失败。"))
	_refresh()
