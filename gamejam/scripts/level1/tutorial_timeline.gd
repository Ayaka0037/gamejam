extends RefCounted

const CHART_PATH := "res://data/level1_tutorial_chart.json"
const SAVED_CHART_PATH := "user://level1_tutorial_chart.json"
const LEVEL_ID := "level_1_tutorial"
const LINE_RATE := 6.5

# Only presentation cues live here. Rail geometry, judgment and contacts come from the chart.
const CUES := [
	{"time": 0.0, "portrait": 80, "line": "这里是花园路列车。", "pointer": "train"},
	{"time": 5.0, "line": ""},
	{"time": 5.2, "portrait": 85},
	{"time": 7.5, "line": "转弯。", "pointer": "away_up"},
	{"time": 11.0, "portrait": 80, "line": "啊，像这样走神的时候就会忘了看车。"},
	{"time": 13.0, "line": "所以我准备集中精神不再走神。", "line_duration": 2.0},
	{"time": 15.4, "hide": true},
	{"time": 18.2, "pointer": "lever"},
	{"time": 24.0, "pointer": "away_left"},
	{"time": 26.8, "portrait": 80, "line": "没有轨道限制，就能随意转向。这时只注意路上有什么就行了，很方便。"},
	{"time": 30.4, "portrait": 85, "line": "有镜子。"},
	{"time": 31.8, "hide": true},
	{"time": 33.0, "pointer": "gate"},
	{"time": 35.2, "pointer": "chart"},
	{"time": 35.6, "portrait": 80, "line": "穿过镜子门之后，需要注意核对门和车的关系来关闭现实。"},
	{"time": 38.8, "portrait": 87, "line": "很重要的是关系，关系不对的话无论怎样转向都没用。"},
	{"time": 43.6, "pointer": "away_right"},
	{"time": 45.0, "hide": true},
	{"time": 49.0, "portrait": 80, "line": "我每天都做这样的工作，并这样提醒自己。"},
	{"time": 53.0, "portrait": 85, "line": "没有特殊情况出现时，我只用维护这些记忆，就是这样。"},
	{"time": 58.0, "hide": true},
]
