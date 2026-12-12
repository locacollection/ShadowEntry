extends RefCounted
# SEDELTA1 decoder. Reconstruct a complete PCK into a fresh file, never
# modify a mounted pack. Caller supplies verified target digest.
# Not wired into release selection yet.
const MAGIC := "SEDELTA1"
const LIMIT := 256 * 1024 * 1024
const HEADER_SIZE := 80
const MAX_OPS := 32768
const BUFFER_SIZE := 128 * 1024


static func _transfer(source: FileAccess, output: FileAccess, count: int) -> bool:
	var remaining := count
	while remaining > 0:
		var amount := mini(remaining, BUFFER_SIZE)
		var data := source.get_buffer(amount)
		if data.size() != amount:
			return false
		output.store_buffer(data)
		if output.get_error() != OK:
			return false
		remaining -= amount
	return true


static func _decode(base: FileAccess, patch: FileAccess, output: FileAccess, base_digest: String, target_digest: String) -> bool:
	var patch_size := patch.get_length()
	var base_size := base.get_length()
	if patch_size < HEADER_SIZE or patch_size > LIMIT or base_size <= 0 or base_size > LIMIT:
		return false
	if patch.get_buffer(8).get_string_from_ascii() != MAGIC:
		return false
	if patch.get_buffer(32).hex_encode() != base_digest or patch.get_buffer(32).hex_encode() != target_digest:
		return false
	var target_size := patch.get_32()
	var count := patch.get_32()
	if target_size <= 0 or target_size > LIMIT or count <= 0 or count > MAX_OPS:
		return false
	var written := 0
	for i in range(count):
		if patch_size - patch.get_position() < 5:
			return false
		var kind := patch.get_8()
		var length := patch.get_32()
		if length <= 0 or length > target_size - written:
			return false
		match kind:
			0:
				if patch_size - patch.get_position() < 4:
					return false
				var offset := patch.get_32()
				if offset > base_size or length > base_size - offset:
					return false
				base.seek(offset)
				if not _transfer(base, output, length):
					return false
			1:
				if length > patch_size - patch.get_position():
					return false
				if not _transfer(patch, output, length):
					return false
			_:
				return false
		written += length
	return written == target_size and patch.get_position() == patch_size


# All three paths must be distinct, application-controlled paths. An
# existing destination is never overwritten. Failure deletes only our temp.
static func reconstruct(base_path: String, patch_path: String, output_path: String, expected_target_sha256: String) -> bool:
	if output_path == base_path or output_path == patch_path or FileAccess.file_exists(output_path):
		return false
	var temp := output_path + ".delta.tmp"
	if temp == base_path or temp == patch_path or FileAccess.file_exists(temp):
		return false
	if expected_target_sha256.length() != 64:
		return false
	var base := FileAccess.open(base_path, FileAccess.READ)
	var patch := FileAccess.open(patch_path, FileAccess.READ)
	if base == null or patch == null:
		return false
	if base.get_length() <= 0 or base.get_length() > LIMIT or patch.get_length() < HEADER_SIZE or patch.get_length() > LIMIT:
		return false
	var base_digest := FileAccess.get_sha256(base_path)
	if base_digest.length() != 64:
		return false
	var output := FileAccess.open(temp, FileAccess.WRITE)
	if output == null:
		return false
	var valid := _decode(base, patch, output, base_digest, expected_target_sha256)
	output.flush()
	valid = valid and output.get_error() == OK
	output.close()
	base.close()
	patch.close()
	if valid and FileAccess.get_sha256(temp) == expected_target_sha256 and not FileAccess.file_exists(output_path):
		if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(output_path)) == OK:
			return true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
	return false
