class_name LevelData
## Parses the plain-text room format.
##
##   key: value lines, then a line with ---, then 22 rows of 40 map characters.
##   sign: col,row[,width]: text   places pixel text in the room.

static func parse(text: String) -> Dictionary:
	var meta := {}
	var rows: Array = []
	var signs: Array = []
	var in_map := false
	for raw in text.split("\n"):
		var line := raw.rstrip("\r")
		if not in_map:
			var s := line.strip_edges()
			if s == "---":
				in_map = true
				continue
			if s == "" or s.begins_with(";"):
				continue
			var idx := s.find(":")
			if idx < 0:
				continue
			var key := s.substr(0, idx).strip_edges()
			var val := s.substr(idx + 1).strip_edges()
			if key == "sign":
				var j := val.find(":")
				var coords := val.substr(0, j).split(",")
				var sg := {"x": int(coords[0]), "y": int(coords[1]), "text": val.substr(j + 1).strip_edges()}
				if coords.size() > 2:
					sg["w"] = int(coords[2])
				signs.append(sg)
			elif meta.has(key):
				meta[key] = str(meta[key]) + " " + val
			else:
				meta[key] = val
		else:
			rows.append(line)
	return {"meta": meta, "rows": rows, "signs": signs}
