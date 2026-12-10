extends SceneTree
## LAN phase 1 over a real localhost WebSocket: a server hosting several
## profiles (server/profile_hub.gd behind server/ws_server.gd), two devices
## logging into different characters and getting only their own updates, a
## reconnect that logs in again with the remembered token, and the game's
## 登录 screen: strict OAuth-only presentation over an insecure local socket;
## the screen must fail closed without exposing role selection, PIN or manual
## character creation. Protocol-routing fixtures use a test-only Hub above.
const ProfileHub = preload("res://tests/support/test_profile_hub.gd")
const WsServer = preload("res://server/ws_server.gd")
const WsLink = preload("res://network/ws_link.gd")
const Wait = preload("res://tests/support/wait.gd")
var failures := 0
var links: Array = []

func _initialize() -> void:call_deferred("run")

func check(ok: bool, note: String) -> void:
	print(("PASS: " if ok else "FAIL: ")+note)
	if not ok:failures += 1

## Profile creation runs synchronously on the server; its response may need
## another I/O turn after that frame. Pump links until the real reply, using
## the shared condition budget. Even Wait's last predicate drains the socket.
func until(condition: Callable) -> bool:
	return await Wait.until(self,func():
		for link in links:link.poll(1.0/60.0)
		return bool(condition.call()))

## A reply is a barrier for this connection's preceding commands/events.
func settle(link) -> bool:
	var answered := [false]
	link.request({"type":"ping"},func(_reply):answered[0] = true)
	return await until(func():return answered[0])

static func remove_tree(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):return
	for sub in DirAccess.get_directories_at(folder):remove_tree(folder.path_join(sub))
	for file in DirAccess.get_files_at(folder):DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

class Device extends RefCounted:
	var link
	var events: Array = []
	var login_info: Dictionary = {}
	var reply: Dictionary = {}
	func _init(url: String) -> void:
		link = WsLink.new(url)
		link.message.connect(func(event):events.append(event))
		link.login_needed.connect(func(info):login_info = info)
	func send_login(command: Dictionary) -> void:
		reply = {}
		link.login(command,func(answer):reply = answer)
	func count(type: String) -> int:
		return events.filter(func(event):return str(event.get("type",""))==type).size()

func run() -> void:
	var dir := "user://remote-login-test-%d" % OS.get_process_id()
	remove_tree(dir)
	var hub = ProfileHub.new(dir.path_join("accounts.json"))
	hub.share_dir = dir.path_join("share")
	root.add_child(hub)
	check(hub.start(),"a multi-profile server starts on an empty accounts file")
	var server = WsServer.new(hub,0,"127.0.0.1")
	root.add_child(server)
	check(server.start()==OK,"it listens on localhost")
	var url := "ws://127.0.0.1:%d" % server.port

	# Two devices, two new characters.
	var alice := Device.new(url)
	var bob := Device.new(url)
	links = [alice.link,bob.link]
	alice.link.connect_now()
	bob.link.connect_now()
	check(await until(func():return not alice.login_info.is_empty() and not bob.login_info.is_empty()),"both devices are asked to log in")
	check(not alice.link.online and alice.login_info.profiles.is_empty() and alice.login_info.allow_create,"legacy fixture keeps its profile routing isolated from the production login screen")
	alice.send_login({"type":"create_profile","name":"Alice","pin":"1111"})
	check(await until(func():return alice.link.online),"Alice creates her character and is in")
	check(bool(alice.reply.get("created",false)) and bool(alice.link.account.admin) and not alice.link.login_token.is_empty(),"as the first character she is the admin, and her device keeps a token")
	bob.send_login({"type":"create_profile","name":"Alice","pin":"2222"})
	check(await until(func():return not bob.reply.is_empty()) and not bob.reply.ok and str(bob.reply.reason).contains("已被使用") and not bob.link.online,"a taken name is refused: %s" % str(bob.reply.get("reason","")))
	bob.send_login({"type":"create_profile","name":"Bob","pin":"2222"})
	check(await until(func():return bob.link.online) and not bool(bob.link.account.admin),"Bob creates his, an ordinary player")
	var snapshot_a: Array = alice.events.filter(func(event):return event.type=="snapshot")
	check(snapshot_a.size()==1 and bool(snapshot_a[0].options.admin) and str(snapshot_a[0].options.account)=="Alice","Alice's snapshot names her account")

	# Each device hears only its own character.
	check(await settle(alice.link) and await settle(bob.link),"both startup streams settle before checking isolation")
	# Presence and party snapshots are queued independently from the ping ACK.
	check(await until(func():return alice.count("presence")>0 and alice.count("party")>0 and bob.count("presence")>0 and bob.count("party")>0),"both devices receive their initial presence and party snapshots")
	alice.events.clear();bob.events.clear()
	alice.link.request({"type":"gm_grant_points","amount":5})
	check(await until(func():return alice.count("profile") > 0),"Alice's GM command updates her device")
	check(await settle(alice.link) and await settle(bob.link),"both streams settle before checking isolation")
	check(bob.events.is_empty(),"Bob's device hears nothing of it: %s" % JSON.stringify(bob.events))
	var bob_reply := {}
	bob.link.request({"type":"gm_grant_points","amount":5},func(answer):bob_reply.merge(answer))
	check(await until(func():return not bob_reply.is_empty()) and not bob_reply.ok and str(bob_reply.reason).contains("管理员"),"Bob's GM command is refused: %s" % str(bob_reply.get("reason","")))
	check(int(hub.backends.bob.session.snapshot().player.stat_points)==0 and int(hub.backends.alice.session.snapshot().player.stat_points)==5,"only Alice's character changed")
	alice.events.clear()
	bob.link.request({"type":"heal"})
	check(await until(func():return bob.count("profile") > 0),"Bob's own command updates his device")
	check(await settle(alice.link) and await settle(bob.link),"both streams settle before checking isolation")
	check(alice.count("profile")==0,"and not Alice's")

	# A dropped connection logs in again by itself with the token.
	var token: String = alice.link.login_token
	for peer in server.clients():
		if hub.profile_of(peer.get_instance_id())=="alice":peer.close()
	check(await until(func():return not alice.link.online),"Alice's connection drops")
	alice.login_info = {}
	check(await until(func():return alice.link.online) and alice.login_info.is_empty() and alice.link.login_token==token,"and comes back logged in, without the login screen")

	# The production login screen never offers PIN or manual profile creation.
	var game_script = load("res://scripts/game.gd")
	game_script.server_url_override = url
	var game = load("res://scenes/main.tscn").instantiate()
	game_script.server_url_override = ""
	game.profile_persistence = false
	root.add_child(game)
	check(await until(func():return is_instance_valid(game.login_screen) and game.login_screen.visible),"the game opens on the 登录 screen")
	var screen = game.login_screen
	check(screen.oauth_button.text=="8BitGo 邮箱验证码登录" and screen.oauth_button.disabled,"plain ws:// disables the 8BitGo login action")
	check(screen.note.text.contains("HTTPS") and screen.find_child("Pin",true,false)==null and screen.find_child("LoginPin",true,false)==null and screen.find_child("Profile_Alice",true,false)==null,"non-web clients get a clear failure with no PIN or role list")
	check(screen.find_child("CreateProfile",true,false)==null and screen.find_child("LoginCreateButton",true,false)==null,"manual character creation is not shown")
	game.queue_free()
	await process_frame

	for link in links:
		link.close()
		for name in ["message","login_needed"]:
			for connection in link.get_signal_connection_list(name):link.disconnect(name,connection.callable)
	links.clear()
	server.stop()
	hub.shut_down()
	server.queue_free()
	hub.queue_free()
	await process_frame
	remove_tree(dir)
	print("REMOTE LOGIN: %d failures" % failures)
	quit(1 if failures else 0)
