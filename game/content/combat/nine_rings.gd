class_name NineRings
extends RefCounted

const RING_COUNT: int = 9
const ALL_RINGS_MASK: int = 0x1FF
const NEAR_RINGS_MASK: int = 0x007
const MID_RINGS_MASK: int = 0x038
const FAR_RINGS_MASK: int = 0x1C0
const RING_NAMES: Array[String] = [
	"近一", "近二", "近三",
	"中一", "中二", "中三",
	"远一", "远二", "远三",
]

static var base_radius: float = 160.0
static var standard_player_radius: float = 12.0
static var mob_spawn_window_seconds: float = 60.0
static var boss_spawn_seconds: float = 61.0
static var absorb_mob_hp_pct: float = 0.01
static var absorb_elite_hp_pct: float = 0.10


static func ring_width() -> float:
	return maxf(base_radius, 8.0) / 8.0


static func core_radius() -> float:
	return ring_width()


static func max_bounded_radius() -> float:
	return core_radius() + maxf(base_radius, 8.0)


static func ring_inner_radius(ring: int) -> float:
	var r := clampi(ring, 1, RING_COUNT)
	return core_radius() + float(r - 1) * ring_width()


static func ring_outer_radius(ring: int) -> float:
	var r := clampi(ring, 1, RING_COUNT)
	if r >= RING_COUNT:
		return INF
	return core_radius() + float(r) * ring_width()


static func ring_visual_outer_radius(ring: int) -> float:
	var r := clampi(ring, 1, RING_COUNT)
	return core_radius() + float(r) * ring_width()


static func ring_name(ring: int) -> String:
	if ring < 1 or ring > RING_COUNT:
		return "无限"
	return RING_NAMES[ring - 1]


static func ring_for_edge_distance(edge_dist: float) -> int:
	var dist := maxf(0.0, edge_dist)
	var core := core_radius()
	if dist <= core:
		return 1
	var rel := dist - core
	if rel > base_radius:
		return RING_COUNT
	return clampi(int(ceilf(rel / ring_width())), 1, RING_COUNT - 1)


static func unit_ring_from_origin(
		origin: Vector2,
		unit_pos: Vector2,
		unit_body_radius: float
) -> int:
	var edge_dist := origin.distance_to(unit_pos) - maxf(unit_body_radius, 0.0)
	return ring_for_edge_distance(edge_dist)


static func mask_from_range(min_ring: int, max_ring: int) -> int:
	if min_ring <= 0 and max_ring <= 0:
		return 0
	var lo := clampi(min_ring if min_ring > 0 else 1, 1, RING_COUNT)
	var hi := clampi(max_ring if max_ring > 0 else lo, lo, RING_COUNT)
	var mask: int = 0
	for r in range(lo, hi + 1):
		mask |= (1 << (r - 1))
	return mask


static func mask_contains_ring(mask: int, ring: int) -> bool:
	if mask <= 0:
		return true
	if ring < 1 or ring > RING_COUNT:
		return false
	return (mask & (1 << (ring - 1))) != 0


static func mask_highest_ring(mask: int) -> int:
	if mask <= 0:
		return 0
	for r in range(RING_COUNT, 0, -1):
		if (mask & (1 << (r - 1))) != 0:
			return r
	return 0


static func mask_outer_radius(mask: int) -> float:
	var highest := mask_highest_ring(mask)
	if highest <= 0:
		return INF
	return ring_outer_radius(highest)


static func mask_visual_outer_radius(mask: int) -> float:
	var highest := mask_highest_ring(mask)
	if highest <= 0:
		return 0.0
	return ring_visual_outer_radius(highest)


static func format_mask(mask: int) -> String:
	if mask <= 0 or (mask & ALL_RINGS_MASK) == ALL_RINGS_MASK:
		return "无限"
	var parts: Array[String] = []
	var r: int = 1
	while r <= RING_COUNT:
		if not mask_contains_ring(mask, r):
			r += 1
			continue
		var start_r := r
		while r + 1 <= RING_COUNT and mask_contains_ring(mask, r + 1):
			r += 1
		if start_r == r:
			parts.append("(%s)" % ring_name(start_r))
		else:
			parts.append("(%s，%s)" % [ring_name(start_r), ring_name(r)])
		r += 1
	return "、".join(parts)


static func engage_center_distance_for_ring(
		ring: int,
		enemy_radius: float,
		player_radius: float
) -> float:
	var min_contact := maxf(enemy_radius, 0.0) + maxf(player_radius, 0.0) + 1.5
	var r := clampi(ring, 1, RING_COUNT)
	if r <= 1:
		return min_contact
	var d := ring_width()
	var desired_edge := core_radius() + (float(r) - 0.35) * d
	return maxf(min_contact, desired_edge + maxf(enemy_radius, 0.0))
