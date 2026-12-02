class_name Weapons
extends RefCounted












const ORDER:= ["pistol", "smg", "shotgun", "rifle"]
# Selectable slots (keys 1-5). "fists" = unarmed: left click punch, right click kick.
const FISTS:= "fists"
const SLOTS:= ["fists", "pistol", "smg", "shotgun", "rifle"]
const MELEE:= {
	"punch": {"reach": 1.25, "radius": 0.55, "height": 1.35, "push": 5.0, "pvp": 12.0},
	"kick": {"reach": 1.45, "radius": 0.6, "height": 0.95, "push": 9.0, "pvp": 20.0},
}


static func display_name(w: String) -> String:
	return "หมัด / เท้า" if w == FISTS else str(DATA.get(w, {}).get("name", w))


static func short_name(w: String) -> String:
	return {"fists": "FISTS", "pistol": "P-9", "smg": "VIPER", "shotgun": "BREAKER", "rifle": "HALCYON"}.get(w, w.to_upper())
const DATA:= {
	"pistol": {"name": "P-9 PISTOL", "model": "pistol", "auto": false, "rate": 4.0, "pellets": 1,
		"spread": 0.004, "range": 90.0, "dmg": 1, "price": 0, "ammo": 60, "pack_price": 100,
		"pitch": 1.0, "db": -3.0, "muzzle": 0.19, "kick": 0.02,
		"hold": {"type": "pistol", "kick_rot": 0.17, "kick_pos": 0.03}},
	"smg": {"name": "VIPER SMG", "model": "weapon_smg", "auto": true, "rate": 11.0, "pellets": 1,
		"spread": 0.03, "range": 70.0, "dmg": 1, "price": 1500, "ammo": 150, "pack_price": 200,
		"pitch": 1.3, "db": -7.0, "muzzle": 0.335, "kick": 0.01,
		"hold": {"type": "long", "butt": Vector3(0, -0.01, 0.25), "fore": Vector2(-0.2, -0.14), "fore_y": -0.0275,
			"push": 0.07, "kick_rot": 0.05, "kick_pos": 0.012}},
	"shotgun": {"name": "BREAKER 12", "model": "weapon_shotgun", "auto": false, "rate": 1.2, "pellets": 8,
		"spread": 0.075, "range": 32.0, "dmg": 1, "price": 2500, "ammo": 30, "pack_price": 250,
		"pitch": 0.7, "db": -1.0, "muzzle": 0.66, "kick": 0.05,
		"hold": {"type": "long", "butt": Vector3(0, -0.035, 0.375), "fore": Vector2(-0.29, -0.19), "fore_y": -0.0425,
			"push": 0.0, "kick_rot": 0.2, "kick_pos": 0.06}},
	"rifle": {"name": "HALCYON R7", "model": "weapon_rifle", "auto": true, "rate": 7.0, "pellets": 1,
		"spread": 0.008, "range": 140.0, "dmg": 2, "price": 4000, "ammo": 120, "pack_price": 300,
		"pitch": 0.88, "db": -3.0, "muzzle": 0.66, "kick": 0.012,
		"hold": {"type": "long", "butt": Vector3(0, -0.02, 0.365), "fore": Vector2(-0.4, -0.17), "fore_y": -0.03,
			"push": 0.0, "kick_rot": 0.06, "kick_pos": 0.02}},
}


static func shop_items() -> Array:

	var items:= []
	for w in ORDER:
		var d: Dictionary = DATA[w]
		if d.price > 0:
			items.append({"id": "gun_" + w, "name": "%s (+%d นัด)" % [d.name, d.ammo], "price": d.price})
	for w in ORDER:
		var d: Dictionary = DATA[w]
		items.append({"id": "ammo_" + w, "name": "กระสุน %s +%d" % [d.name, d.ammo], "price": d.pack_price})
	items.append({"id": "armor", "name": "เสื้อเกราะ (+100 เกราะ)", "price": 600})
	return items
