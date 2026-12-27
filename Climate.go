package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/teslamotors/vehicle-command/pkg/account"
	"github.com/teslamotors/vehicle-command/pkg/protocol"
	"github.com/teslamotors/vehicle-command/pkg/vehicle"
)

const (
	userAgent      = "TMB/0.3.0"
	totalTimeout   = 40 * time.Second
	privateKeyPath = ".config/voltmenu/private.pem"
)

type inputPayload struct {
	Action string `json:"action"`
	VIN    string `json:"vin"`
	Token  string `json:"token"`
	// Set by the app only when a seat or wheel function is being turned on while climate is off.
	EnsureClimate bool `json:"ensureClimate"`
	// Set by the app only for front seat heat/cool, from a fresh climate read.
	SeatPlan *seatPlan `json:"seatPlan"`
}

// seatPlan lists the modes to stop on the requested front seat.
// For level > 0 they are stopped before the target; for level 0 they are the whole command.
type seatPlan struct {
	AutoOff bool `json:"autoOff"`
	HeatOff bool `json:"heatOff"`
	CoolOff bool `json:"coolOff"`
}

type outputPayload struct {
	OK      bool   `json:"ok"`
	Message string `json:"message"`
	// Partial means something changed on the vehicle (or ok is true) but the request did not complete.
	Partial bool `json:"partial,omitempty"`
}

type parsedAction struct {
	kind    string
	temp    int
	limit   int
	seatPos vehicle.SeatPosition
	level   int
	enabled bool
}

func writeResult(ok bool, msg string) {
	writeOutput(outputPayload{OK: ok, Message: msg})
}

func writeOutput(out outputPayload) {
	enc := json.NewEncoder(os.Stdout)
	enc.SetEscapeHTML(false)
	_ = enc.Encode(out)
}

func isValidVIN(vin string) bool {
	if len(vin) != 17 {
		return false
	}
	for i := 0; i < len(vin); i++ {
		c := vin[i]
		switch {
		case c >= '0' && c <= '9':
		case c >= 'A' && c <= 'H':
		case c >= 'J' && c <= 'N':
		case c == 'P':
		case c >= 'R' && c <= 'Z':
		default:
			return false
		}
	}
	return true
}

func seatPositionByIndex(idx int) (vehicle.SeatPosition, bool) {
	switch idx {
	case 0:
		return vehicle.SeatFrontLeft, true
	case 1:
		return vehicle.SeatFrontRight, true
	case 2:
		return vehicle.SeatSecondRowLeft, true
	case 3:
		return vehicle.SeatSecondRowRight, true
	case 4:
		return vehicle.SeatThirdRowLeft, true
	case 5:
		return vehicle.SeatThirdRowRight, true
	default:
		return 0, false
	}
}

func parseAction(raw string) (parsedAction, bool) {
	switch raw {
	case "winter", "on", "off":
		return parsedAction{kind: raw}, true
	case "wheel:0":
		return parsedAction{kind: "wheel", enabled: false}, true
	case "wheel:1":
		return parsedAction{kind: "wheel", enabled: true}, true
	case "auto:0:0":
		return parsedAction{kind: "auto", seatPos: vehicle.SeatFrontLeft, enabled: false}, true
	case "auto:0:1":
		return parsedAction{kind: "auto", seatPos: vehicle.SeatFrontLeft, enabled: true}, true
	case "auto:1:0":
		return parsedAction{kind: "auto", seatPos: vehicle.SeatFrontRight, enabled: false}, true
	case "auto:1:1":
		return parsedAction{kind: "auto", seatPos: vehicle.SeatFrontRight, enabled: true}, true
	}

	if strings.HasPrefix(raw, "temp:") {
		parts := strings.Split(raw, ":")
		if len(parts) != 2 {
			return parsedAction{}, false
		}
		t, err := strconv.Atoi(parts[1])
		if err != nil || t < 16 || t > 28 {
			return parsedAction{}, false
		}
		return parsedAction{kind: "temp", temp: t}, true
	}

	if strings.HasPrefix(raw, "charge:") {
		parts := strings.Split(raw, ":")
		if len(parts) != 2 {
			return parsedAction{}, false
		}
		limit, err := strconv.Atoi(parts[1])
		if err != nil || limit < 50 || limit > 100 {
			return parsedAction{}, false
		}
		return parsedAction{kind: "charge", limit: limit}, true
	}

	if strings.HasPrefix(raw, "heat:") {
		parts := strings.Split(raw, ":")
		if len(parts) != 3 {
			return parsedAction{}, false
		}
		posIdx, err1 := strconv.Atoi(parts[1])
		lvl, err2 := strconv.Atoi(parts[2])
		if err1 != nil || err2 != nil || lvl < 0 || lvl > 3 {
			return parsedAction{}, false
		}
		pos, ok := seatPositionByIndex(posIdx)
		if !ok {
			return parsedAction{}, false
		}
		return parsedAction{kind: "heat", seatPos: pos, level: lvl}, true
	}

	if strings.HasPrefix(raw, "cool:") {
		parts := strings.Split(raw, ":")
		if len(parts) != 3 {
			return parsedAction{}, false
		}
		posIdx, err1 := strconv.Atoi(parts[1])
		lvl, err2 := strconv.Atoi(parts[2])
		if err1 != nil || err2 != nil || (posIdx != 0 && posIdx != 1) || lvl < 0 || lvl > 3 {
			return parsedAction{}, false
		}
		pos, ok := seatPositionByIndex(posIdx)
		if !ok {
			return parsedAction{}, false
		}
		return parsedAction{kind: "cool", seatPos: pos, level: lvl}, true
	}

	return parsedAction{}, false
}

func classifyError(err error) string {
	if err == nil {
		return ""
	}
	if errors.Is(err, context.DeadlineExceeded) {
		return "요청 시간이 초과되었습니다. 차량이 절전 상태이거나 오프라인일 수 있습니다."
	}
	msg := strings.ToLower(err.Error())
	switch {
	case strings.Contains(msg, "not paired"),
		strings.Contains(msg, "virtual key"),
		strings.Contains(msg, "unknown key"),
		strings.Contains(msg, "keychain"),
		strings.Contains(msg, "public key"):
		return "차량에 가상 키가 등록되지 않았습니다. Tesla 앱에서 가상 키를 등록해 주세요."
	case strings.Contains(msg, "offline"),
		strings.Contains(msg, "asleep"),
		strings.Contains(msg, "vehicle_unavailable"),
		strings.Contains(msg, "408"):
		return "차량이 오프라인이거나 절전 상태입니다."
	case strings.Contains(msg, "unauthorized"),
		strings.Contains(msg, "forbidden"),
		strings.Contains(msg, "401"),
		strings.Contains(msg, "403"),
		strings.Contains(msg, "token"):
		return "인증에 실패했습니다. 다시 로그인해 주세요."
	case strings.Contains(msg, "climate"):
		return "공조가 꺼져 있어 실행할 수 없습니다. 먼저 공조를 켜 주세요."
	default:
		return "차량 명령 실행에 실패했습니다."
	}
}

func runWinter(ctx context.Context, v *vehicle.Vehicle) (bool, string) {
	if err := v.ClimateOn(ctx); err != nil {
		return false, classifyError(err)
	}

	var failed []string
	if err := v.ChangeClimateTemp(ctx, 22, 22); err != nil {
		failed = append(failed, "온도 설정")
	}

	seats := map[vehicle.SeatPosition]vehicle.Level{
		vehicle.SeatFrontLeft:      vehicle.LevelMed,
		vehicle.SeatFrontRight:     vehicle.LevelMed,
		vehicle.SeatSecondRowLeft:  vehicle.LevelMed,
		vehicle.SeatSecondRowRight: vehicle.LevelMed,
	}
	if err := v.SetSeatHeater(ctx, seats); err != nil {
		failed = append(failed, "시트 열선")
	}

	if err := v.SetSteeringWheelHeater(ctx, true); err != nil {
		failed = append(failed, "핸들 열선")
	}

	if len(failed) > 0 {
		return true, fmt.Sprintf("공조를 켰으나 일부 설정에 실패했습니다: %s", strings.Join(failed, ", "))
	}
	return true, "겨울철 공조 설정을 완료했습니다."
}

func runAction(ctx context.Context, v *vehicle.Vehicle, act parsedAction) (bool, string) {
	switch act.kind {
	case "winter":
		return runWinter(ctx, v)
	case "on":
		if err := v.ClimateOn(ctx); err != nil {
			return false, classifyError(err)
		}
		return true, "공조를 켰습니다."
	case "off":
		if err := v.ClimateOff(ctx); err != nil {
			return false, classifyError(err)
		}
		return true, "공조를 껐습니다."
	case "temp":
		t := float32(act.temp)
		if err := v.ChangeClimateTemp(ctx, t, t); err != nil {
			return false, classifyError(err)
		}
		return true, fmt.Sprintf("목표 온도를 %d도로 설정했습니다.", act.temp)
	case "charge":
		if err := v.ChangeChargeLimit(ctx, int32(act.limit)); err != nil {
			return false, classifyError(err)
		}
		return true, fmt.Sprintf("충전 목표를 %d%%로 설정했습니다.", act.limit)
	case "wheel":
		if err := v.SetSteeringWheelHeater(ctx, act.enabled); err != nil {
			return false, classifyError(err)
		}
		if act.enabled {
			return true, "핸들 열선을 켰습니다."
		}
		return true, "핸들 열선을 껐습니다."
	case "heat":
		seats := map[vehicle.SeatPosition]vehicle.Level{
			act.seatPos: vehicle.Level(act.level),
		}
		if err := v.SetSeatHeater(ctx, seats); err != nil {
			return false, classifyError(err)
		}
		if act.level == 0 {
			return true, "시트 열선을 껐습니다."
		}
		return true, fmt.Sprintf("시트 열선을 %d단계로 설정했습니다.", act.level)
	case "cool":
		if err := v.SetSeatCooler(ctx, vehicle.Level(act.level), act.seatPos); err != nil {
			return false, classifyError(err)
		}
		if act.level == 0 {
			return true, "시트 통풍을 껐습니다."
		}
		return true, fmt.Sprintf("시트 통풍을 %d단계로 설정했습니다.", act.level)
	case "auto":
		if err := v.AutoSeatAndClimate(ctx, []vehicle.SeatPosition{act.seatPos}, act.enabled); err != nil {
			return false, classifyError(err)
		}
		seat := "운전석"
		if act.seatPos == vehicle.SeatFrontRight {
			seat = "조수석"
		}
		if act.enabled {
			return true, seat + " 시트 자동 모드를 켰습니다."
		}
		return true, seat + " 시트 자동 모드를 껐습니다."
	default:
		return false, "지원하지 않는 명령입니다."
	}
}

// requiresClimate reports whether the action turns on a seat heater, seat cooler,
// seat auto mode or the wheel heater.
func requiresClimate(act parsedAction) bool {
	switch act.kind {
	case "heat", "cool":
		return act.level > 0
	case "wheel", "auto":
		return act.enabled
	default:
		return false
	}
}

func isFrontSeatLevel(act parsedAction) bool {
	return (act.kind == "heat" || act.kind == "cool") &&
		(act.seatPos == vehicle.SeatFrontLeft || act.seatPos == vehicle.SeatFrontRight)
}

// runFrontSeat stops conflicting modes on one front seat, then applies the target. No retry.
func runFrontSeat(ctx context.Context, v *vehicle.Vehicle, act parsedAction, plan seatPlan) outputPayload {
	type step struct {
		name string
		run  func() (bool, string)
	}
	stop := func(kind string) func() (bool, string) {
		return func() (bool, string) {
			return runAction(ctx, v, parsedAction{kind: kind, seatPos: act.seatPos})
		}
	}
	var stops []step
	// Auto must be stopped first, otherwise it can override the manual levels.
	if plan.AutoOff {
		stops = append(stops, step{"자동 모드", stop("auto")})
	}
	if plan.HeatOff {
		stops = append(stops, step{"열선", stop("heat")})
	}
	if plan.CoolOff {
		stops = append(stops, step{"통풍", stop("cool")})
	}

	seat := "운전석"
	if act.seatPos == vehicle.SeatFrontRight {
		seat = "조수석"
	}

	changed := false
	var failed []string
	reason := ""
	for _, s := range stops {
		ok, msg := s.run()
		if ok {
			changed = true
			continue
		}
		failed = append(failed, s.name)
		reason = msg
		// Do not apply a target while a previous mode may still be active.
		if act.level > 0 {
			return outputPayload{OK: changed, Partial: changed,
				Message: fmt.Sprintf("%s %s를 끄지 못해 새 설정은 보내지 않았습니다. %s", seat, s.name, msg)}
		}
	}

	if act.level == 0 {
		if len(failed) > 0 {
			return outputPayload{OK: changed, Partial: changed,
				Message: fmt.Sprintf("%s 끄기에 실패한 항목: %s. %s", seat, strings.Join(failed, ", "), reason)}
		}
		return outputPayload{OK: true, Message: seat + " 시트 기능을 껐습니다."}
	}

	ok, msg := runAction(ctx, v, act)
	if !ok {
		if changed {
			msg = "이전 시트 모드는 껐지만 새 설정에 실패했습니다. " + msg
		}
		return outputPayload{OK: changed, Partial: changed, Message: msg}
	}
	return outputPayload{OK: true, Message: msg}
}

func run(ctx context.Context, v *vehicle.Vehicle, act parsedAction, plan *seatPlan) outputPayload {
	if plan != nil && isFrontSeatLevel(act) {
		return runFrontSeat(ctx, v, act, *plan)
	}
	ok, msg := runAction(ctx, v, act)
	return outputPayload{OK: ok, Message: msg}
}

// runWithClimate turns climate on first, then applies the seat or wheel command. No retry.
func runWithClimate(ctx context.Context, v *vehicle.Vehicle, act parsedAction, plan *seatPlan) outputPayload {
	if err := v.ClimateOn(ctx); err != nil {
		return outputPayload{Message: "공조를 켜지 못해 시트·핸들 명령은 실행하지 않았습니다. " + classifyError(err)}
	}
	out := run(ctx, v, act, plan)
	if !out.OK || out.Partial {
		// Climate did change, so report ok to let the app refresh its state.
		return outputPayload{OK: true, Partial: true, Message: "공조는 켰지만 시트·핸들 설정에 실패했습니다. " + out.Message}
	}
	out.Message = "공조를 켠 뒤 " + out.Message
	return out
}

func main() {
	rawInput, err := io.ReadAll(io.LimitReader(os.Stdin, 64*1024))
	if err != nil {
		writeResult(false, "입력을 읽지 못했습니다.")
		return
	}

	var in inputPayload
	if err := json.Unmarshal(rawInput, &in); err != nil {
		writeResult(false, "입력 형식이 올바르지 않습니다.")
		return
	}

	in.VIN = strings.ToUpper(strings.TrimSpace(in.VIN))
	in.Action = strings.TrimSpace(in.Action)
	in.Token = strings.TrimSpace(in.Token)

	if !isValidVIN(in.VIN) {
		writeResult(false, "올바른 차량 식별 번호(VIN)가 아닙니다.")
		return
	}

	act, ok := parseAction(in.Action)
	if !ok {
		writeResult(false, "허용되지 않은 명령입니다.")
		return
	}

	if in.Token == "" {
		writeResult(false, "인증 토큰이 없습니다.")
		return
	}

	homeDir, err := os.UserHomeDir()
	if err != nil {
		writeResult(false, "개인 키 경로를 찾을 수 없습니다.")
		return
	}
	keyPath := filepath.Join(homeDir, privateKeyPath)
	key, err := protocol.LoadPrivateKey(keyPath)
	if err != nil {
		writeResult(false, "개인 키를 불러오지 못했습니다.")
		return
	}

	ctx, cancel := context.WithTimeout(context.Background(), totalTimeout)
	defer cancel()

	acct, err := account.New(in.Token, userAgent)
	if err != nil {
		writeResult(false, "계정 세션을 초기화하지 못했습니다.")
		return
	}

	v, err := acct.GetVehicle(ctx, in.VIN, key, nil)
	if err != nil {
		writeResult(false, classifyError(err))
		return
	}

	if err := v.Connect(ctx); err != nil {
		writeResult(false, classifyError(err))
		return
	}
	defer v.Disconnect()

	if err := v.StartSession(ctx, []protocol.Domain{protocol.DomainInfotainment}); err != nil {
		writeResult(false, classifyError(err))
		return
	}

	execute := run
	if in.EnsureClimate && requiresClimate(act) {
		execute = runWithClimate
	}
	writeOutput(execute(ctx, v, act, in.SeatPlan))
}
