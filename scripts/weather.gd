@tool
class_name Weather
extends RefCounted
## Погода и настроение по главам. Лежит отдельно от game.gd, чтобы его мог читать и редактор (сцена-превью локаций).

## Погода и настроение по главам: от ясного дня к грозе и мёртвой ночи.
const DATA := {
	1: {"sky": 0x9fcdea, "amb": 0xfff0dc, "amb_e": 0.62, "sun": 0xffe2b0, "sun_e": 2.4, "fog": 0xcfe0ec, "fog_d": 0.003,
		"vol": 0.004, "rain": 0.0, "bolt": 0.0, "wind": 0.0, "sat": 1.1, "con": 1.02, "bri": 1.0, "bulb": 0xffd9a0, "bulb_e": 1.0, "lit": 0.0},
	2: {"sky": 0x79858f, "amb": 0xc4ccd6, "amb_e": 0.5, "sun": 0xb9c2cc, "sun_e": 0.75, "fog": 0x7f8b96, "fog_d": 0.009,
		"vol": 0.012, "rain": 0.35, "bolt": 0.0, "wind": 0.12, "sat": 0.85, "con": 1.04, "bri": 0.98, "bulb": 0xffcf94, "bulb_e": 0.9, "lit": 0.25},
	3: {"sky": 0x2c3440, "amb": 0x8a98b0, "amb_e": 0.52, "sun": 0x7d8eb0, "sun_e": 0.32, "fog": 0x2a323d, "fog_d": 0.016,
		"vol": 0.02, "rain": 0.8, "bolt": 0.55, "wind": 0.35, "sat": 0.62, "con": 1.1, "bri": 0.96, "bulb": 0xe6dcc8, "bulb_e": 0.75, "lit": 0.4},
	4: {"sky": 0x10151d, "amb": 0x6a7a98, "amb_e": 0.46, "sun": 0x5a6aa0, "sun_e": 0.16, "fog": 0x11161f, "fog_d": 0.024,
		"vol": 0.028, "rain": 1.0, "bolt": 1.0, "wind": 0.7, "sat": 0.4, "con": 1.16, "bri": 0.95, "bulb": 0xd6d6e6, "bulb_e": 0.6, "lit": 0.3},
	5: {"sky": 0x070910, "amb": 0x7c86a0, "amb_e": 0.44, "sun": 0x6878a8, "sun_e": 0.18, "fog": 0x090b12, "fog_d": 0.014,
		"vol": 0.012, "rain": 0.0, "bolt": 0.0, "wind": 0.1, "sat": 0.16, "con": 1.2, "bri": 0.97, "bulb": 0xffe6c0, "bulb_e": 0.9, "lit": 0.55},
	# эпилог ветки «Месть»: сентябрь, солнце — миру вернули краски
	6: {"sky": 0xa6d6f2, "amb": 0xfff2de, "amb_e": 0.7, "sun": 0xffe6b8, "sun_e": 2.6, "fog": 0xd8e8f0, "fog_d": 0.002,
		"vol": 0.004, "rain": 0.0, "bolt": 0.0, "wind": 0.0, "sat": 1.22, "con": 1.0, "bri": 1.03, "bulb": 0xffd9a0, "bulb_e": 1.0, "lit": 0.0},
}

## Погода не по главе, а особая (6 — эпилог). 0 — как обычно.
static var override: int = 0


## Множитель яркости ламп: в тёмных главах лампы светят сильнее, чтобы сцена читалась.
const LIGHT_MUL := [1.0, 1.0, 1.3, 1.8, 2.3, 2.3]


static func at(ch: int) -> Dictionary:
	if override > 0:
		return DATA[override]
	return DATA[clampi(ch, 1, 5)]
