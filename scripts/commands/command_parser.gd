extends RefCounted


static func token_at(line: String, caret: int = -1) -> Dictionary:
	var length := line.length()
	var pos := clampi(length if caret < 0 else caret, 0, length)
	var index: int = 0
	var i: int = 0
	while i < length:
		if line[i] in [" ", "\t"]:
			if pos == i:
				return _token_span(line, i, i, index, false)
			i += 1
			continue
		var span := _scan_token(line, i, index)
		i = span["end"]
		if pos <= i:
			return span
		index += 1
	return _token_span(line, pos, pos, index, false)


static func _scan_token(line: String, start: int, index: int) -> Dictionary:
	var quote := ""
	var quoted := false
	var escaped := false
	var i := start
	while i < line.length():
		var ch := line[i]
		if escaped:
			escaped = false
		elif ch == "\\":
			escaped = true
		elif quote != "":
			if ch == quote:
				quote = ""
		elif ch in ["\"", "'"]:
			quote = ch
			quoted = true
		elif ch in [" ", "\t"]:
			break
		i += 1
	return _token_span(line, start, i, index, quoted)


static func parse(line: String) -> Dictionary:
	var args := PackedStringArray()
	var current := ""
	var quote := ""
	var started := false
	var escaped := false
	for ch in line.strip_edges():
		if escaped:
			current += ch
			escaped = false
			continue
		if ch == "\\":
			escaped = true
			continue
		if quote != "":
			if ch == quote:
				quote = ""
			else:
				current += ch
			continue
		if ch in ["\"", "'"]:
			quote = ch
			started = true
			continue
		if ch in [" ", "\t"]:
			if started:
				args.append(current)
				current = ""
				started = false
			continue
		current += ch
		started = true
	return _finish_parse(args, current, quote, escaped, started)


static func _finish_parse(
		args: PackedStringArray,
		current: String,
		quote: String,
		escaped: bool,
		started: bool
) -> Dictionary:
	if quote != "":
		return {"ok": false, "command": "", "args": PackedStringArray(), "error": "引号没有闭合"}
	if escaped:
		current += "\\"
	if started:
		args.append(current)
	if args.is_empty():
		return {"ok": true, "command": "", "args": PackedStringArray(), "error": ""}
	return {"ok": true, "command": args[0], "args": args.slice(1), "error": ""}


static func _token_span(
		line: String, start: int, end: int, index: int, quoted: bool
) -> Dictionary:
	return {
		"start": start,
		"end": end,
		"index": index,
		"quoted": quoted,
		"text": line.substr(start, end - start),
	}
