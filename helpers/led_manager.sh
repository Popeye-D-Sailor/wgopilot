#!/bin/sh
# ==============================================================================
# Helper: Router Hardware LED Status Manager (Colors & Pulse Triggers)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
load_config

LED_SYS_DIR="/sys/class/leds"

# Config keys
ACTIVE_LED=$(get_config_value "LED_DEVICE")
LED_MODE=$(get_config_value "LED_MODE" "pulse")

get_available_leds() {
    [ -d "$LED_SYS_DIR" ] || return 1
    ls -1 "$LED_SYS_DIR" 2>/dev/null | awk '$0 != "led"'
}

# Apply state: connected | failover | killswitch | off
set_led_state() {
    local state="$1"
    ACTIVE_LED=$(get_config_value "LED_DEVICE")
    LED_MODE=$(get_config_value "LED_MODE" "pulse")
    [ -z "$ACTIVE_LED" ] && return 0
    local led_path="${LED_SYS_DIR}/${ACTIVE_LED}"
    [ -d "$led_path" ] || return 0

    # Cache original hardware trigger if not already recorded
    local orig_cached=$(get_config_value "LED_ORIG_TRIGGER")
    if [ -z "$orig_cached" ]; then
        local cur_trig
        cur_trig=$(grep -o '\[.*\]' "${led_path}/trigger" 2>/dev/null | tr -d '[]')
        if [ -n "$cur_trig" ] && [ "$cur_trig" != "timer" ] && [ "$cur_trig" != "heartbeat" ]; then
            set_config_value "LED_ORIG_TRIGGER" "$cur_trig"
        fi
    fi

    case "$state" in
        connected)
            if [ "$LED_MODE" = "pulse" ] || [ "$LED_MODE" = "heartbeat" ]; then
                if grep -q "heartbeat" "${led_path}/trigger" 2>/dev/null; then
                    echo "heartbeat" > "${led_path}/trigger" 2>/dev/null
                else
                    echo "timer" > "${led_path}/trigger" 2>/dev/null
                    echo "1200" > "${led_path}/delay_on" 2>/dev/null
                    echo "1200" > "${led_path}/delay_off" 2>/dev/null
                fi
            else
                echo "default-on" > "${led_path}/trigger" 2>/dev/null
                local max_b=$(cat "${led_path}/max_brightness" 2>/dev/null || echo 1)
                echo "$max_b" > "${led_path}/brightness" 2>/dev/null
            fi
            ;;
        failover)
            # Fast warning blink (150ms on / 150ms off)
            echo "timer" > "${led_path}/trigger" 2>/dev/null
            echo "150" > "${led_path}/delay_on" 2>/dev/null
            echo "150" > "${led_path}/delay_off" 2>/dev/null
            ;;
        killswitch|off)
            echo "none" > "${led_path}/trigger" 2>/dev/null
            echo "0" > "${led_path}/brightness" 2>/dev/null
            ;;
    esac
    echo "$state" > /tmp/wgopilot_led.state 2>/dev/null
}

_led_live_state() {
    if [ -f /tmp/wgopilot_standby_paused ] || [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0" 2>/dev/null)" = "1" ]; then
        echo "off"
        return 0
    fi
    if is_ovpn_active 2>/dev/null; then
        echo "connected"
        return 0
    fi
    local _iface _hs
    _iface=$(detect_interface 2>/dev/null)
    [ -z "$_iface" ] && _iface="${INTERFACE:-wgopilot}"
    _hs=$(get_handshake_age "" "$_iface" 2>/dev/null)
    if [ -n "$_hs" ] && [ "$_hs" -ge 0 ] && [ "$_hs" -lt 180 ] 2>/dev/null; then
        echo "connected"
    elif [ "$(get_config_value "KILL_SWITCH" "1" 2>/dev/null)" = "1" ]; then
        echo "killswitch"
    else
        echo "off"
    fi
}

led_menu() {
    while true; do
        clear_screen
        ACTIVE_LED=$(get_config_value "LED_DEVICE")
        LED_MODE=$(get_config_value "LED_MODE" "pulse")

        hr
        echo "    💡  ROUTER HARDWARE LED MANAGER 💡    "
        hr
        echo "Active LED  : ${ACTIVE_LED:-None (Off)}"
        echo "Active Mode : ${LED_MODE}"
        hd
        echo "Detected Router Hardware LEDs:"
        local leds=$(get_available_leds)
        if [ -z "$leds" ]; then
            echo "  (No controllable LEDs in sysfs)"
        else
            local idx=1
            for l in $leds; do
                local mark=" "
                [ "$l" = "$ACTIVE_LED" ] && mark="🟢"
                echo "  ${idx}) ${mark} ${l}"
                idx=$((idx + 1))
            done
        fi
        hr
        echo "Actions:"
        echo "  S) 💡 Select Active LED"
        echo "  M) 🔄 Toggle Mode (Pulse vs Solid)"
        echo "  T) 🧪 Test LED Patterns"
        echo "  D) ⚪ Disable LED Control"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, S/M/T/D, 00, ?]: "
        if ! read_choice L_OPT; then return 0; fi

        case "$L_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "settings"
                ;;
            [sS])
                if [ -z "$leds" ]; then
                    echo ""
                    echo "⚠️ No controllable LEDs detected."
                    pause
                    continue
                fi
                echo ""
                printf "Enter LED name or # [0 cancel]: "
                if ! read_choice USER_LED; then return 0; fi
                USER_LED=$(echo "$USER_LED" | awk '{print $1}')

                if [ -z "$USER_LED" ] || [ "$USER_LED" = "0" ]; then
                    echo "⏩ Operation cancelled."
                    pause
                    continue
                fi

                if echo "$USER_LED" | grep -qE '^[0-9]+$'; then
                    local chosen_led=$(echo "$leds" | sed -n "${USER_LED}p")
                    [ -n "$chosen_led" ] && USER_LED="$chosen_led"
                fi

                if [ -d "${LED_SYS_DIR}/${USER_LED}" ]; then
                    set_config_value "LED_DEVICE" "$USER_LED"
                    set_config_value "LED_MODE" "${LED_MODE:-pulse}"
                    echo "✓ Active LED configured: $USER_LED"
                    set_led_state "$(_led_live_state)"
                else
                    display_error_banner "LED Device Not Found" \
                        "Hardware LED '$USER_LED' was not found in '$LED_SYS_DIR'." \
                        "Select a valid LED number or name from the list displayed on screen."
                fi
                pause
                ;;
            [mM])
                if [ -z "$leds" ]; then
                    echo ""
                    echo "⚠️ No controllable LEDs detected."
                    pause
                    continue
                fi
                if [ "$LED_MODE" = "pulse" ]; then
                    set_config_value "LED_MODE" "solid"
                    echo "✓ Switched to Solid ON mode."
                else
                    set_config_value "LED_MODE" "pulse"
                    echo "✓ Switched to Pulse / Breathing mode."
                fi
                set_led_state "$(_led_live_state)"
                pause
                ;;
            [tT])
                if [ -z "$leds" ]; then
                    echo ""
                    echo "⚠️ No controllable LEDs detected."
                    pause
                    continue
                fi
                echo ""
                echo "Testing Connected State (Pulse)..."
                set_led_state "connected"
                sleep 3
                echo "Testing Failover (Rapid Blink)..."
                set_led_state "failover"
                sleep 3
                echo "Testing Kill Switch State (Off)..."
                set_led_state "killswitch"
                sleep 2
                set_led_state "$(_led_live_state)"
                echo "✓ Test complete. Restored to normal."
                pause
                ;;
            [dD])
                restore_led_state
                remove_config_value "LED_DEVICE"
                echo "✓ LED disabled (hardware restored)."
                pause
                ;;
            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
        esac
    done
}

restore_led_state() {
    [ -z "$ACTIVE_LED" ] && ACTIVE_LED=$(get_config_value "LED_DEVICE")
    [ -z "$ACTIVE_LED" ] && return 0
    local led_path="${LED_SYS_DIR}/${ACTIVE_LED}"
    [ -d "$led_path" ] || return 0
    local orig_trig=$(get_config_value "LED_ORIG_TRIGGER")
    orig_trig=${orig_trig:-"default-on"}
    echo "$orig_trig" > "${led_path}/trigger" 2>/dev/null
    remove_config_value "LED_ORIG_TRIGGER" 2>/dev/null
}

test_led_blink() {
    local target_led="$1"
    local out_mode="$2"
    [ -z "$target_led" ] && target_led=$(get_config_value "LED_DEVICE")
    target_led=$(printf '%s' "$target_led" | tr -d '\r\n ')
    if [ -z "$target_led" ]; then
        if [ "$out_mode" = "--json" ]; then
            printf '{"status":"error","message":"Select a router hardware LED first before testing."}\n'
        else
            echo "❌ Select a router hardware LED first before testing."
        fi
        return 1
    fi
    case "$target_led" in
        led)
            if [ "$out_mode" = "--json" ]; then
                printf '{"status":"error","message":"Generic unnamed pwm-leds device (led) cannot be tested; select a named router LED."}\n'
            else
                echo "❌ Generic unnamed 'led' device is excluded."
            fi
            return 1
            ;;
        */*|*..*|*[!A-Za-z0-9:._-]*)
            if [ "$out_mode" = "--json" ]; then
                printf '{"status":"error","message":"Invalid router LED device name."}\n'
            else
                echo "❌ Invalid router LED device name."
            fi
            return 1
            ;;
    esac
    local led_path="${LED_SYS_DIR}/${target_led}"
    if [ ! -d "$led_path" ]; then
        if [ "$out_mode" = "--json" ]; then
            printf '{"status":"error","message":"Hardware LED '\''%s'\'' was not found on this router."}\n' "$target_led"
        else
            echo "❌ Hardware LED '${target_led}' was not found in ${LED_SYS_DIR}."
        fi
        return 1
    fi

    local saved_trig="" saved_bright="" saved_don="" saved_doff="" max_b=""
    saved_trig=$(sed -n 's/.*\[\([^]]*\)\].*/\1/p' "${led_path}/trigger" 2>/dev/null | head -n1)
    saved_bright=$(cat "${led_path}/brightness" 2>/dev/null | tr -dc '0-9')
    max_b=$(cat "${led_path}/max_brightness" 2>/dev/null | tr -dc '0-9')
    [ -z "$max_b" ] || [ "$max_b" -le 0 ] 2>/dev/null && max_b=1
    if [ "$saved_trig" = "timer" ]; then
        saved_don=$(cat "${led_path}/delay_on" 2>/dev/null | tr -dc '0-9')
        saved_doff=$(cat "${led_path}/delay_off" 2>/dev/null | tr -dc '0-9')
    fi

    _restore_tested_led() {
        if [ -n "$saved_trig" ] && [ -w "${led_path}/trigger" ]; then
            echo "$saved_trig" > "${led_path}/trigger" 2>/dev/null || true
            if [ "$saved_trig" = "timer" ]; then
                [ -n "$saved_don" ] && echo "$saved_don" > "${led_path}/delay_on" 2>/dev/null || true
                [ -n "$saved_doff" ] && echo "$saved_doff" > "${led_path}/delay_off" 2>/dev/null || true
            fi
        fi
        if [ -n "$saved_bright" ] && [ -w "${led_path}/brightness" ]; then
            if [ -z "$saved_trig" ] || [ "$saved_trig" = "none" ] || [ "$saved_trig" = "default-on" ]; then
                echo "$saved_bright" > "${led_path}/brightness" 2>/dev/null || true
            fi
        fi
    }
    trap '_restore_tested_led' INT TERM

    if grep -qw "timer" "${led_path}/trigger" 2>/dev/null; then
        echo "timer" > "${led_path}/trigger" 2>/dev/null || true
        echo "125" > "${led_path}/delay_on" 2>/dev/null || true
        echo "125" > "${led_path}/delay_off" 2>/dev/null || true
        sleep 3
    else
        echo "none" > "${led_path}/trigger" 2>/dev/null || true
        if command -v usleep >/dev/null 2>&1; then
            local _bi=0
            while [ "$_bi" -lt 6 ]; do
                echo "$max_b" > "${led_path}/brightness" 2>/dev/null || true
                usleep 250000 2>/dev/null || sleep 1
                echo "0" > "${led_path}/brightness" 2>/dev/null || true
                usleep 250000 2>/dev/null || true
                _bi=$((_bi + 1))
            done
        else
            local _bs=0
            while [ "$_bs" -lt 3 ]; do
                echo "$max_b" > "${led_path}/brightness" 2>/dev/null || true
                sleep 1
                echo "0" > "${led_path}/brightness" 2>/dev/null || true
                _bs=$((_bs + 1))
            done
        fi
    fi

    _restore_tested_led
    trap - INT TERM

    if [ "$out_mode" = "--json" ]; then
        printf '{"status":"ok","led":"%s","message":"Blinked router LED '\''%s'\'' for 3 seconds and restored prior state."}\n' "$target_led" "$target_led"
    else
        echo "✓ Blinked router LED '${target_led}' for 3 seconds and restored prior state."
    fi
    return 0
}

case "$1" in
    --set)
        set_led_state "$2"
        exit 0
        ;;
    --restore)
        restore_led_state
        exit 0
        ;;
    --test)
        test_led_blink "$2" "$3"
        exit $?
        ;;
    --test-json)
        test_led_blink "$2" "--json"
        exit $?
        ;;
    *)
        led_menu
        exit $?
        ;;
esac

