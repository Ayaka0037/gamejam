extends Node

const ChartReader = preload("res://scripts/data/chart_loader.gd")
const ManifestReader = preload("res://scripts/data/asset_manifest_loader.gd")

const CHART_PATH: String = "res://data/level1_chart.json"
const MANIFEST_PATH: String = "res://data/asset_manifest.json"


func _ready() -> void:
	var chart: ChartReader.LoadResult = ChartReader.load_from_file(CHART_PATH)
	if chart.ok:
		print("[MILESTONE0] 谱面配置通过。站名 %s，节点 %d 个，判定模式 %s。" % [
			chart.data.station_name, chart.data.nodes.size(), chart.data.judgment_mode
		])
		for warning: String in chart.warnings:
			push_warning("[MILESTONE0] %s" % warning)
	else:
		push_error("[MILESTONE0] 谱面配置校验失败。\n%s" % "\n".join(chart.errors))

	var report: ManifestReader.ValidationReport = ManifestReader.validate_manifest(MANIFEST_PATH)
	var message: String = "[MILESTONE0] %s" % ManifestReader.format_report(report)
	if report.ok:
		print(message)
	else:
		push_error(message)
