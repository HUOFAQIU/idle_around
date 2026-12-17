class_name BattlePauseTimer
extends RefCounted

enum Reason {
	NONE,
	ADJUSTING,
	RESUME_COUNTDOWN,
}

const AUTO_RESUME_DELAY_MS: int = 10000

var reason: Reason = Reason.NONE
var monotonic_clock_ms: Callable = Callable()
var _deadline_ms: int = -1
var _run_id: int = -1


func is_paused() -> bool:
	return reason != Reason.NONE


func is_adjusting() -> bool:
	return reason == Reason.ADJUSTING


func is_resume_countdown() -> bool:
	return reason == Reason.RESUME_COUNTDOWN


func now_ms() -> int:
	if monotonic_clock_ms.is_valid():
		return int(monotonic_clock_ms.call())
	return Time.get_ticks_msec()


func reset() -> void:
	reason = Reason.NONE
	_deadline_ms = -1
	_run_id = -1


func begin_adjustment() -> void:
	reason = Reason.ADJUSTING
	_deadline_ms = -1
	_run_id = -1


func finish_adjustment(start_countdown: bool, current_run_id: int) -> void:
	if not start_countdown:
		reset()
		return
	reason = Reason.RESUME_COUNTDOWN
	_deadline_ms = now_ms() + AUTO_RESUME_DELAY_MS
	_run_id = current_run_id


func poll_resume(current_run_id: int, allow_countdown: bool) -> bool:
	if reason != Reason.RESUME_COUNTDOWN:
		return false
	if not allow_countdown or _deadline_ms < 0 or _run_id != current_run_id:
		reset()
		return false
	if now_ms() < _deadline_ms:
		return false
	reset()
	return true


func remaining_ms(current_run_id: int) -> int:
	if reason != Reason.RESUME_COUNTDOWN or _deadline_ms < 0 or _run_id != current_run_id:
		return 0
	return maxi(0, _deadline_ms - now_ms())


func remaining_seconds(current_run_id: int) -> int:
	var ms := remaining_ms(current_run_id)
	return ceili(float(ms) / 1000.0) if ms > 0 else 0


func reason_name() -> String:
	return String(Reason.keys()[reason])
