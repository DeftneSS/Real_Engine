class_name WeaponStats
extends RefCounted
## Rows are Kind (sword, bow, staff). Columns are Rarity (uncommon to legendary).
## Sword deals the least and grants the most health. Bow deals more and grants
## less health. Staff deals the most and grants none. Staff health stays 0.

enum Kind { WAND, STAFF, SWORD }
enum Rarity { UNCOMMON, RARE, EPIC, LEGENDARY }

const KIND_NAMES: PackedStringArray = ["Varita", "Bastón", "Espada"]
const SCENES: Array[PackedScene] = [
	preload("res://weapon/wand/wand.tscn"),
	preload("res://weapon/staff/staff.tscn"),
	preload("res://weapon/sword/sword.tscn"),
]
const DAMAGE: Array = [
	[5, 7, 9, 11],
	[10, 14, 18, 22],
	[12, 18, 24, 30],
]
const HEALTH: Array = [
	[2, 2, 4, 4],
	[2, 3, 4, 5],
	[4, 6, 8, 10],
]

const RARITY_NAMES: PackedStringArray = ["Poco común", "Rara", "Épica", "Legendaria"]
const RARITY_COLORS: Array[Color] = [
	Color(0.35, 0.8, 0.4),
	Color(0.35, 0.6, 1.0),
	Color(0.72, 0.4, 0.95),
	Color(1.0, 0.72, 0.28),
]
## Uncommon 40, rare 30, epic 20, legendary 10.
const RARITY_WEIGHTS: PackedInt32Array = [40, 30, 20, 10]

static func damage(kind: Kind, rarity: Rarity) -> int:
	return int(DAMAGE[kind][rarity])


static func health(kind: Kind, rarity: Rarity) -> int:
	return int(HEALTH[kind][rarity])


static func roll_rarity() -> Rarity:
	var roll: int = randi() % 100
	var accumulated: int = 0
	for rarity: int in RARITY_WEIGHTS.size():
		accumulated += RARITY_WEIGHTS[rarity]
		if roll < accumulated:
			return rarity
	return Rarity.UNCOMMON


static func roll_offers(count: int = 3) -> PackedInt32Array:
	var offers: PackedInt32Array = PackedInt32Array()
	for _i: int in count:
		offers.append(randi() % Kind.size())
		offers.append(roll_rarity())
	return offers


static func apply(weapon: Weapon, kind: Kind, rarity: Rarity) -> void:
	var amount: int = damage(kind, rarity)
	for component: AttackComponent in weapon.attack_components:
		component.damage = amount
	for component: AttackComponent in weapon.skill_components:
		component.damage = amount
