class_name AssetManifestLoader
extends RefCounted

const CATEGORIES: Array[String] = ["bg", "train", "track", "props", "character", "ui", "audio"]


class AssetEntry extends RefCounted:
	var id: String
	var category: String
	var path: String
	var required: bool
	var source_hint: String
	var description: String


class ValidationReport extends RefCounted:
	var ok: bool = false
	var schema_errors: PackedStringArray = []
	var missing_required: Array[AssetEntry] = []
	var missing_optional: Array[AssetEntry] = []
	var present_count: int = 0
	var total_count: int = 0


static func validate_manifest(path: String) -> ValidationReport:
	var report: ValidationReport = ValidationReport.new()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		report.schema_errors.append("无法打开资源清单 %s（错误码 %d）" % [path, FileAccess.get_open_error()])
		return report

	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		report.schema_errors.append("%s 第 %d 行 JSON 解析失败：%s" % [
			path, json.get_error_line(), json.get_error_message()
		])
		return report

	if not json.data is Dictionary:
		report.schema_errors.append("资源清单根结构必须是对象")
		return report
	var fields: Dictionary = json.data
	var version: Variant = fields.get("schema_version")
	if not (version is int or version is float) or version != 1:
		report.schema_errors.append("schema_version 必须为 1")

	var raw_assets: Variant = fields.get("assets")
	if not raw_assets is Array:
		report.schema_errors.append("assets 必须是数组")
		return report
	var assets: Array = raw_assets
	report.total_count = assets.size()
	var ids: Dictionary[String, bool] = {}
	for index: int in range(assets.size()):
		var prefix: String = "assets[%d]." % index
		if not assets[index] is Dictionary:
			report.schema_errors.append("assets[%d] 必须是对象" % index)
			continue
		var entry: AssetEntry = _parse_entry(assets[index], prefix, ids, report)
		if entry == null:
			continue
		if FileAccess.file_exists(entry.path) or ResourceLoader.exists(entry.path):
			report.present_count += 1
		elif entry.required:
			report.missing_required.append(entry)
		else:
			report.missing_optional.append(entry)

	report.ok = report.schema_errors.is_empty() and report.missing_required.is_empty()
	return report


static func _parse_entry(
	fields: Dictionary, prefix: String, ids: Dictionary[String, bool], report: ValidationReport
) -> AssetEntry:
	var error_count: int = report.schema_errors.size()
	var entry: AssetEntry = AssetEntry.new()
	entry.id = _nonempty_string(fields, "id", prefix, report)
	if not entry.id.is_empty():
		if ids.has(entry.id):
			report.schema_errors.append("%sid 重复：%s" % [prefix, entry.id])
		ids[entry.id] = true

	entry.category = _nonempty_string(fields, "category", prefix, report)
	if entry.category not in CATEGORIES:
		report.schema_errors.append("%scategory 不合法：%s" % [prefix, entry.category])
	entry.path = _nonempty_string(fields, "path", prefix, report)
	if not entry.path.begins_with("res://assets/") or entry.path.ends_with("/") \
			or entry.path != entry.path.simplify_path() or "\\" in entry.path:
		report.schema_errors.append("%spath 必须指向 res://assets/ 内的文件" % prefix)
	var required: Variant = fields.get("required")
	if required is bool:
		entry.required = required
	else:
		report.schema_errors.append("%srequired 必须是布尔值" % prefix)
	entry.source_hint = _nonempty_string(fields, "source_hint", prefix, report)
	entry.description = _nonempty_string(fields, "description", prefix, report)
	return entry if report.schema_errors.size() == error_count else null


static func _nonempty_string(
	fields: Dictionary, key: String, prefix: String, report: ValidationReport
) -> String:
	var value: Variant = fields.get(key)
	if value is String and not (value as String).strip_edges().is_empty():
		return value
	report.schema_errors.append("%s%s 必须是非空字符串" % [prefix, key])
	return ""


static func format_report(report: ValidationReport) -> String:
	var lines: PackedStringArray = [
		"资源校验%s。清单 %d 项，已就位 %d 项，缺失必需 %d 项，缺失可选 %d 项，格式错误 %d 项。" % [
			"通过" if report.ok else "未通过", report.total_count, report.present_count,
			report.missing_required.size(), report.missing_optional.size(), report.schema_errors.size()
		]
	]
	for error: String in report.schema_errors:
		lines.append("格式错误：%s" % error)
	_append_missing(lines, "缺失必需", report.missing_required)
	_append_missing(lines, "缺失可选", report.missing_optional)
	return "\n".join(lines)


static func _append_missing(
	lines: PackedStringArray, label: String, entries: Array[AssetEntry]
) -> void:
	for entry: AssetEntry in entries:
		lines.append("%s：%s（%s；来源：%s）" % [
			label, entry.path, entry.description, entry.source_hint
		])
