extends "res://server/profile_hub.gd"
## 旧的 PIN RPC 只供既有隔离玩法夹具创建多角色；生产 ProfileHub 从不启用这个覆盖。

func _legacy_pin_protocol_enabled() -> bool:
	return true

func handle(connection: int, command: Dictionary) -> Dictionary:
	var type := str(command.get("type",""))
	if type=="login":_mark_as_test_identity(accounts.find(str(command.get("name",""))))
	var reply: Dictionary = super.handle(connection,command)
	if type=="create_profile" and bool(reply.get("ok",false)):
		_mark_as_test_identity(accounts.find(str(command.get("name",""))))
	return reply

func _mark_as_test_identity(entry: Dictionary) -> void:
	if entry.is_empty() or not str(entry.get("8bitgo_subject_hash","")).is_empty():return
	# 设备令牌测试也经过生产相同的 OAuth 身份标记校验，但用户标识只是假数据。
	entry["8bitgo_subject_hash"] = ("isolated-test-profile:"+str(entry.get("id",""))).sha256_text()
	accounts.save_file()
