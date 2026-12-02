class_name Game
extends RefCounted


static var city: City
static var player: Player
static var cam: CameraRig
static var cars: Array = []
static var npcs: Array = []
static var night:= 0.0
static var detail:= 1.0
static var gameplay: Gameplay
static var net = null  # NetSync (untyped to avoid a class cycle)
