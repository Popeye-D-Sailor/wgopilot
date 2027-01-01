#!/bin/sh
# ==============================================================================
# Helper: WGOPilot Tunnel Config (.conf) Import & Customization Wizard
# Imports external .conf files into wg_config/<provider>/<airport>/
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

trap 'rm -rf "/tmp/wg_import_$$" 2>/dev/null; rm -f /tmp/wg_import_*_$$.tmp /tmp/wg_imp_*_$$.tmp /tmp/wg_paste_$$.conf 2>/dev/null' EXIT INT TERM HUP

detect_provider_from_conf() {
    local conf="$1"
    local ep=$(parse_conf_value "$conf" "Endpoint")
    case "$ep" in
        *surfshark*) echo "surfshark" ;;
        *nordvpn*)   echo "nordvpn" ;;
        *mullvad*)   echo "mullvad" ;;
        *proton*)    echo "protonvpn" ;;
        *pia*|*privateinternetaccess*) echo "pia" ;;
        *)           echo "${PROVIDER:-custom}" ;;
    esac
}

detect_airport_from_conf() {
    local conf="$1"
    local ep=$(parse_conf_value "$conf" "Endpoint")
    local host=$(parse_endpoint_host "$ep" | tr 'A-Z' 'a-z')
    local bname=$(basename "$conf" .conf | tr 'A-Z' 'a-z')
    local hay="${host} ${bname}"

    # Check aliases database in a single awk pass
    if [ -f "$ALIAS_FILE" ]; then
        local m_alias=$(awk -F'[=:]' -v h="$hay" '
            NF >= 2 {
                code = tolower($1); city = tolower($2)
                gsub(/[ \r\t]/, "", code); gsub(/[ \r\t]/, "", city)
                if (city != "" && index(h, city) > 0) { print code; exit }
            }
        ' "$ALIAS_FILE" 2>/dev/null)
        if [ -n "$m_alias" ]; then
            echo "$m_alias"
            return 0
        fi
    fi

    # Check airports database in a single awk pass
    if [ -f "$AIRPORTS_FILE" ]; then
        local m_ap=$(awk -F'[:=]' -v h="$hay" '
            NF >= 3 {
                city = tolower($1); code = tolower($3)
                gsub(/[ \r\t]/, "", city); gsub(/[ \r\t]/, "", code)
                if (city != "" && index(h, city) > 0) { print code; exit }
            }
        ' "$AIRPORTS_FILE" 2>/dev/null)
        if [ -n "$m_ap" ]; then
            echo "$m_ap"
            return 0
        fi
    fi

    # Common provider server prefixes (e.g. us-hou -> iah)
    case "$host" in
        *-hou*|*houston*) echo "iah" ; return 0 ;;
        *-dal*|*dallas*)  echo "dfw" ; return 0 ;;
        *-chi*|*chicago*) echo "ord" ; return 0 ;;
        *-nyc*|*-new*)    echo "nyc" ; return 0 ;;
        *-mia*|*miami*)   echo "mia" ; return 0 ;;
        *-atl*|*atlanta*) echo "atl" ; return 0 ;;
        *-lax*|*los-ang*) echo "lax" ; return 0 ;;
        *-sfo*|*san-fran*)echo "sfo" ; return 0 ;;
        *-sea*|*seattle*) echo "sea" ; return 0 ;;
        *-lon*|*london*)  echo "lhr" ; return 0 ;;
        *-par*|*paris*)   echo "cdg" ; return 0 ;;
    esac

    echo "custom"
}

import_single_conf() {
    local src="$1"
    local norm_pref="$2" # 1 = yes, 0 = no, empty = ask
    local key_pref="$3"  # 1 = use active, 0 = keep, empty = ask

    [ ! -f "$src" ] && return 1

    local bname
    bname=$(basename "$src" .conf | tr -cd 'a-zA-Z0-9_-')
    if [ -z "$bname" ]; then
        echo "⚠️ Skipping invalid filename: $(basename "$src")"
        return 1
    fi
    local s_ep=$(parse_conf_value "$src" "Endpoint")
    local s_pk=$(parse_conf_value "$src" "PublicKey")
    local s_priv=$(parse_conf_value "$src" "PrivateKey")
    local s_addr=$(parse_conf_value "$src" "Address")
    local s_dns=$(parse_conf_value "$src" "DNS")
    local s_mtu=$(parse_conf_value "$src" "MTU")
    local s_ka=$(parse_conf_value "$src" "PersistentKeepalive")
    local s_psk=$(parse_conf_value "$src" "PresharedKey")
    local s_aips=$(parse_conf_value "$src" "AllowedIPs")

    if [ -z "$s_ep" ] || [ -z "$s_pk" ]; then
        echo "⚠️ Skipping $bname: missing Endpoint/Key."
        return 1
    fi

    if ! validate_vpn_profile_file "$src" 0; then
        echo "❌ Rejected ${bname}.conf: ${VPN_PROFILE_ERR:-Invalid WireGuard config}"
        return 1
    fi

    local prov=$(detect_provider_from_conf "$src" | tr -cd 'a-zA-Z0-9_-')
    [ -z "$prov" ] && prov="custom"
    local ap=$(detect_airport_from_conf "$src" | tr -cd 'a-zA-Z0-9_-')
    [ -z "$ap" ] && ap="custom"
    local target_dir=""
    if [ "$prov" = "custom" ]; then
        target_dir="${CONFIG_DIR}/custom/outbound_vpn"
    else
        target_dir="${CONFIG_DIR}/${prov}/${ap}"
    fi
    local _imp_old_u
    _imp_old_u=$(umask)
    umask 077
    mkdir -p "$target_dir" 2>/dev/null
    chmod 700 "$target_dir" 2>/dev/null
    umask "$_imp_old_u"

    local iface="${INTERFACE:-$(detect_interface)}"
    local act_priv=$(uci -q get network.${iface}.private_key)
    local act_mtu=$(get_effective_mtu "$iface")
    local act_dns="${DNS:-$(uci -q get network.${iface}.dns)}"
    local act_ka="${KEEPALIVE:-${DEFAULT_WG_KEEPALIVE:-25}}"
    local act_ip=$(get_effective_tunnel_ip "$iface")

    local final_priv="$s_priv"
    local final_mtu="${s_mtu:-$act_mtu}"
    local final_dns="${s_dns:-$act_dns}"
    local final_ka="${s_ka:-$act_ka}"
    local final_addr="${s_addr:-${act_ip:-10.5.0.2/16}}"

    echo ""
    hd
    echo "Importing: ${bname}.conf"
    echo "Detected : ${prov}/${ap}"

    # Check if normalization is needed
    local diffs=""
    [ "$s_mtu" != "$act_mtu" ] && diffs="${diffs}  • MTU: ${s_mtu:-none} -> ${act_mtu}\n"
    [ "$s_ka" != "$act_ka" ] && diffs="${diffs}  • Keepalive: ${s_ka:-none} -> ${act_ka}s\n"
    [ -n "$act_dns" ] && [ "$s_dns" != "$act_dns" ] && diffs="${diffs}  • DNS: ${s_dns:-none} -> ${act_dns}\n"

    local do_norm=0
    if [ -n "$diffs" ]; then
        if [ "$norm_pref" = "1" ]; then
            do_norm=1
        elif [ "$norm_pref" = "0" ]; then
            do_norm=0
        elif [ -t 0 ]; then
            printf "%b" "$diffs"
            if confirm_prompt "Apply wgopilot network settings?" "y"; then
                do_norm=1
            fi
        fi
    fi

    if [ $do_norm -eq 1 ]; then
        final_mtu="$act_mtu"
        final_ka="$act_ka"
        [ -n "$act_dns" ] && final_dns="$act_dns"
    fi

    # Check PrivateKey
    local use_act_key=0
    if is_wireguard_key_valid "$act_priv"; then
        if ! is_wireguard_key_valid "$s_priv"; then
            use_act_key=1
        elif [ "$s_priv" != "$act_priv" ]; then
            if [ "$key_pref" = "1" ]; then
                use_act_key=1
            elif [ "$key_pref" = "0" ]; then
                use_act_key=0
            elif [ -t 0 ]; then
                if confirm_prompt "Use router active PrivateKey?" "y"; then
                    use_act_key=1
                fi
            fi
        fi
    fi

    [ $use_act_key -eq 1 ] && final_priv="$act_priv"
    final_priv=${final_priv:-"YOUR_CLIENT_PRIVATE_KEY"}
    local final_dns_fmt=$(format_dns_for_conf "$final_dns")
    local final_addr_fmt=$(format_cidr_for_conf "$final_addr")
    local final_aips_fmt=$(format_cidr_for_conf "${s_aips:-0.0.0.0/0, ::/0}")

    local out_file="${target_dir}/${bname}.conf"
    local stage_dir="/tmp/wg_import_$$"
    local stage_file="${stage_dir}/${bname}.conf"
    _imp_old_u=$(umask)
    umask 077
    if ! mkdir -p "$stage_dir" 2>/dev/null || ! chmod 700 "$stage_dir" 2>/dev/null; then
        umask "$_imp_old_u"
        unset -v final_priv act_priv s_priv s_psk
        echo "❌ Failed to create secure staging directory."
        return 1
    fi
    if ! {
        echo "[Interface]"
        echo "PrivateKey = ${final_priv}"
        echo "Address = ${final_addr_fmt}"
        [ -n "$final_dns_fmt" ] && echo "DNS = ${final_dns_fmt}"
        echo "MTU = ${final_mtu}"
        echo ""
        echo "[Peer]"
        echo "PublicKey = ${s_pk}"
        echo "Endpoint = ${s_ep}"
        echo "AllowedIPs = ${final_aips_fmt}"
        echo "PersistentKeepalive = ${final_ka}"
        [ -n "$s_psk" ] && echo "PresharedKey = ${s_psk}"
    } > "$stage_file" 2>/dev/null; then
        rm -f "$stage_file" 2>/dev/null
        umask "$_imp_old_u"
        unset -v final_priv act_priv s_priv s_psk
        echo "❌ Failed to stage config file."
        return 1
    fi
    chmod 600 "$stage_file" 2>/dev/null
    if [ "$final_priv" != "YOUR_CLIENT_PRIVATE_KEY" ]; then
        if ! command -v vault_scrub_conf_file >/dev/null 2>&1 || ! vault_scrub_conf_file "$stage_file" "$out_file" >/dev/null 2>&1; then
            rm -f "$stage_file" 2>/dev/null
            umask "$_imp_old_u"
            unset -v final_priv act_priv s_priv s_psk
            echo "❌ Failed to secure PrivateKey in Hardware Vault; import aborted."
            return 1
        fi
    fi
    chmod 600 "$stage_file" 2>/dev/null
    if ! mv -f "$stage_file" "$out_file" 2>/dev/null; then
        rm -f "$stage_file" 2>/dev/null
        umask "$_imp_old_u"
        unset -v final_priv act_priv s_priv s_psk
        echo "❌ Failed to move sealed config to target."
        return 1
    fi
    chmod 600 "$out_file" 2>/dev/null
    rmdir "$stage_dir" 2>/dev/null || true
    umask "$_imp_old_u"
    unset -v final_priv act_priv s_priv s_psk
    if [ "$prov" = "custom" ]; then
        echo "✓ Imported -> custom/outbound_vpn/${bname}.conf"
    else
        echo "✓ Imported -> ${prov}/${ap}/${bname}.conf"
    fi
    return 0
}

scan_and_import_candidates() {
    clear_screen
    hr
    echo "   🔍  SCANNING FOR .CONF CONFIG FILES    "
    hr
    echo "Searching /etc/wireguard, /root, /tmp..."
    echo ""

    local tmp_list="/tmp/wg_import_scan_$$.tmp"
    rm -f "$tmp_list" 2>/dev/null

    for scan_dir in /etc/wireguard /root /tmp /mnt; do
        [ -d "$scan_dir" ] || continue
        find "$scan_dir" -maxdepth 2 -type f -name "*.conf" 2>/dev/null >> "$tmp_list"
    done

    # Exclude internal wg_config files
    local filtered_list="/tmp/wg_import_flt_$$.tmp"
    rm -f "$filtered_list" 2>/dev/null
    if [ -s "$tmp_list" ]; then
        grep -v "/wg_config/" "$tmp_list" 2>/dev/null | grep -v "/vpn_config/" | grep -v "/tmp/dnsmasq" | grep -v "wgopilot_bypass" | sort -u > "$filtered_list"
    fi
    rm -f "$tmp_list" 2>/dev/null

    local total_found=0
    [ -s "$filtered_list" ] && total_found=$(wc -l < "$filtered_list" | tr -d ' ')

    if [ "$total_found" -eq 0 ]; then
        echo "No external .conf files found."
        rm -f "$filtered_list" 2>/dev/null
        pause "Press Enter to return..."
        return 0
    fi

    echo "Found $total_found file(s):"
    hd
    local idx=1
    while IFS= read -r f; do
        echo "  $idx) $f"
        idx=$((idx + 1))
    done < "$filtered_list"
    hd

    if ! confirm_prompt "Import these config files?" "y"; then
        rm -f "$filtered_list" 2>/dev/null
        echo "⏩ Import cancelled."
        pause "Press Enter to return..."
        return 0
    fi

    echo ""
    local norm_all=0
    if confirm_prompt "Apply wgopilot settings to all?" "y"; then
        norm_all=1
    fi

    local sync_key_all=0
    if confirm_prompt "Sync all to router active PrivateKey?" "y"; then
        sync_key_all=1
    fi

    local count=0
    local imported_scan="/tmp/wg_imp_scan_ok_$$.tmp"
    rm -f "$imported_scan" 2>/dev/null
    while IFS= read -r f; do
        if import_single_conf "$f" "$norm_all" "$sync_key_all"; then
            count=$((count + 1))
            echo "$f" >> "$imported_scan"
        fi
    done < "$filtered_list"

    echo ""
    hr
    echo "🎉 Imported $count config file(s)!"
    hr

    if [ "$count" -gt 0 ] && [ -t 0 ]; then
        echo ""
        if confirm_prompt "Delete imported source files?" "n"; then
            local del_cnt=0
            while IFS= read -r f; do
                if [ -f "$f" ]; then
                    rm -f "$f" 2>/dev/null && del_cnt=$((del_cnt + 1))
                fi
            done < "$imported_scan"
            echo "✓ Deleted $del_cnt source file(s)."
        fi
    fi
    rm -f "$imported_scan" "$filtered_list" 2>/dev/null
    pause "Press Enter to return..."
}

manual_path_import() {
    clear_screen
    hr
    echo "   📁  MANUAL CONFIG FILE IMPORT          "
    hr
    echo "Enter path to a .conf file or a folder"
    echo "containing multiple .conf files."
    echo ""
    printf "Source path [0 cancel, 00]: "
    local in_path
    if ! read_choice in_path; then return 0; fi
    [ "$in_path" = "00" ] && return 99
    { [ -z "$in_path" ] || [ "$in_path" = "0" ]; } && return 0

    if [ -f "$in_path" ]; then
        if import_single_conf "$in_path"; then
            echo ""
            if [ -t 0 ] && confirm_prompt "Delete source file?" "n"; then
                rm -f "$in_path" 2>/dev/null
                echo "✓ Deleted source file: $in_path"
            fi
        fi
        echo ""
        pause "Press Enter to return..."
    elif [ -d "$in_path" ]; then
        local cf_count=$(find "$in_path" -maxdepth 2 -type f -name "*.conf" 2>/dev/null | wc -l | tr -d ' ')
        if [ "$cf_count" -eq 0 ]; then
            echo "❌ No .conf files found in $in_path."
            pause "Press Enter to return..."
            return 0
        fi

        echo "Found $cf_count .conf file(s) in $in_path."
        local norm_all=0
        if confirm_prompt "Apply wgopilot settings to all?" "y"; then
            norm_all=1
        fi
        local sync_key_all=0
        if confirm_prompt "Sync all to router active PrivateKey?" "y"; then
            sync_key_all=1
        fi

        local count=0
        local imported_man="/tmp/wg_imp_man_$$.tmp"
        local dir_list_tmp="/tmp/wg_imp_dir_$$.tmp"
        rm -f "$imported_man" "$dir_list_tmp" 2>/dev/null
        find "$in_path" -maxdepth 2 -type f -name "*.conf" 2>/dev/null > "$dir_list_tmp"
        while IFS= read -r f; do
            [ -z "$f" ] && continue
            if import_single_conf "$f" "$norm_all" "$sync_key_all"; then
                echo "$f" >> "$imported_man"
            fi
        done < "$dir_list_tmp"
        rm -f "$dir_list_tmp" 2>/dev/null
        [ -f "$imported_man" ] && count=$(wc -l < "$imported_man" | tr -d ' ')

        echo ""
        hr
        echo "🎉 Imported $count config file(s)!"
        hr

        if [ "$count" -gt 0 ] && [ -t 0 ]; then
            echo ""
            if confirm_prompt "Delete imported source files?" "n"; then
                while IFS= read -r f; do
                    rm -f "$f" 2>/dev/null
                done < "$imported_man"
                echo "✓ Deleted imported source files."

                # Safety check: Never delete system root/tmp/etc folders
                case "$in_path" in
                    /|/root|/root/|/tmp|/tmp/|/etc|/etc/|/etc/wireguard|/etc/wireguard/|/usr*|/var*|/bin*|/sbin*)
                        ;;
                    *)
                        local remaining=$(ls -A "$in_path" 2>/dev/null)
                        if [ -z "$remaining" ]; then
                            if confirm_prompt "Remove empty source directory?" "n"; then
                                rmdir "$in_path" 2>/dev/null && echo "✓ Removed directory: $in_path"
                            fi
                        fi
                        ;;
                esac
            fi
        fi
        rm -f "$imported_man" 2>/dev/null
        pause "Press Enter to return..."
    else
        echo "❌ Path not found: $in_path"
        pause "Press Enter to return..."
    fi
}

paste_conf_wizard() {
    clear_screen
    hr
    echo "    📋  PASTE TUNNEL CONFIG (.conf) 📋    "
    hr
    echo "Open your .conf file on your computer,"
    echo "copy the text, and paste it here."
    hr
    printf "Profile name (e.g. us-east) [0/00]: "
    local prof_name=""
    if ! read_choice prof_name; then return 0; fi
    [ "$prof_name" = "00" ] && return 99
    prof_name=$(echo "$prof_name" | tr -dc 'a-zA-Z0-9_-')
    { [ -z "$prof_name" ] || [ "$prof_name" = "0" ]; } && return 0

    local stage_dir="/tmp/wg_import_$$"
    local tmp_paste="${stage_dir}/paste_${prof_name}.conf"
    local _pw_old_u
    _pw_old_u=$(umask)
    umask 077
    if ! mkdir -p "$stage_dir" 2>/dev/null || ! chmod 700 "$stage_dir" 2>/dev/null; then
        umask "$_pw_old_u"
        echo "❌ Failed to create secure staging directory."
        pause
        return 1
    fi
    : > "$tmp_paste" 2>/dev/null
    chmod 600 "$tmp_paste" 2>/dev/null
    echo ""
    echo "Paste your .conf text below."
    echo "Type 'END' on a new line when done:"
    hd

    while IFS= read -r line; do
        local trimmed=$(echo "$line" | tr -d '\r')
        if [ "$trimmed" = "END" ] || [ "$trimmed" = "end" ]; then
            break
        fi
        printf '%s\n' "$trimmed" >> "$tmp_paste"
    done

    if [ ! -s "$tmp_paste" ]; then
        echo "⚠️ No config content received."
        rm -rf "$stage_dir" 2>/dev/null
        umask "$_pw_old_u"
        pause
        return 0
    fi

    # Strip UTF-8 BOM if present
    strip_utf8_bom "$tmp_paste" 2>/dev/null || true

    if ! validate_vpn_profile_file "$tmp_paste" 0; then
        echo "❌ Invalid profile: $VPN_PROFILE_ERR"
        rm -rf "$stage_dir" 2>/dev/null
        umask "$_pw_old_u"
        pause
        return 1
    fi

    local target_dir="${CONFIG_DIR}/custom/outbound_vpn"
    mkdir -p "$target_dir" 2>/dev/null
    chmod 700 "$target_dir" 2>/dev/null
    local dest_file="${target_dir}/${prof_name}.conf"
    if ! command -v vault_scrub_conf_file >/dev/null 2>&1 || ! vault_scrub_conf_file "$tmp_paste" "$dest_file" >/dev/null 2>&1; then
        echo "❌ Failed to secure PrivateKey in Hardware Vault; paste aborted."
        rm -rf "$stage_dir" 2>/dev/null
        umask "$_pw_old_u"
        pause
        return 1
    fi
    chmod 600 "$tmp_paste" 2>/dev/null
    if ! mv -f "$tmp_paste" "$dest_file" 2>/dev/null; then
        echo "❌ Failed to save config file."
        rm -rf "$stage_dir" 2>/dev/null
        umask "$_pw_old_u"
        pause
        return 1
    fi
    chmod 600 "$dest_file" 2>/dev/null
    rm -rf "$stage_dir" 2>/dev/null
    umask "$_pw_old_u"
    echo ""
    echo "✓ Saved: custom/outbound_vpn/${prof_name}.conf"
    pause
    return 0
}

show_pc_upload_guide() {
    clear_screen
    local lan_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr)
    lan_ip="${lan_ip%%/*}"
    [ -z "$lan_ip" ] && lan_ip="192.168.1.1"

    hr
    echo "     💡  HOW TO COPY FROM YOUR PC  💡     "
    hr
    echo "From Windows (PowerShell or CMD) or Mac:"
    echo "(Standard terminal - NO Admin needed)"
    echo ""
    echo "Run this command on your computer:"
    echo "  scp -O *.conf root@${lan_ip}:/tmp/"
    echo ""
    echo "Important Details:"
    echo "  • The '-O' flag uses legacy SCP mode"
    echo "    required by OpenWrt (Dropbear)."
    echo "  • Works in PowerShell, CMD, or Terminal."
    echo "  • Once uploaded to /tmp/, use Option 2"
    echo "    to scan and import the files."
    hr
    pause
}

run_import_wizard() {
    while true; do
        clear_screen
        hr
        echo "   📥  IMPORT TUNNEL CONFIG FILES 📥      "
        hr
        echo "Import personal .conf files into wgopilot"
        echo "organized by provider and airport code."
        hr
        echo "  1) 📋 Paste .conf text directly"
        echo "  2) 🔍 Scan router storage (/tmp, /root)"
        echo "  3) 📁 Specify file or directory path"
        echo "  4) 💡 Copy from PC (PowerShell/CMD)"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-4, 00, ?]: "
        local choice
        if ! read_choice choice; then return 0; fi
        choice=$(echo "$choice" | awk '{print $1}')

        case "$choice" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "configs"
                ;;
            1) paste_conf_wizard; [ $? -eq 99 ] && return 99 ;;
            2) scan_and_import_candidates; [ $? -eq 99 ] && return 99 ;;
            3) manual_path_import; [ $? -eq 99 ] && return 99 ;;
            4) show_pc_upload_guide; [ $? -eq 99 ] && return 99 ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *) ;;
        esac
    done
}

case "$1" in
    --scan) scan_and_import_candidates ;;
    --paste) paste_conf_wizard ;;
    --guide) show_pc_upload_guide ;;
    --file) [ -n "$2" ] && import_single_conf "$2" "1" "1" ;;
    *) run_import_wizard; exit $? ;;
esac

