#!/bin/bash

# ==========================================================
# LP INSTALLER
# LightingPlays Official Installer
# Version: v1.6 (Expanded Extra Options Edition)
# ==========================================================

VERSION="v1.6"
INSTALLER_URL="https://raw.githubusercontent.com/node2ws-glitch/LPINSTALLER/main/see.sh"
SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAST_MODE=false

# COLORS
CYAN='\033[1;36m'
PURPLE='\033[1;35m'
GREEN='\033[1;32m'
RED='\033[1;31m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'
NC='\033[0m'

# ----------------------------------------------------------
# Changelog Data
# ----------------------------------------------------------
show_changelog() {
    clear
    echo
    echo -e "${CYAN}  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "  ${YELLOW}📜 LP INSTALLER CHANGELOG${NC} ${GRAY}(Current: $VERSION)${NC}"
    echo -e "${CYAN}  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo

    echo -e "  ${PURPLE}[v1.6]${NC} ${GREEN}Expanded Extra Options Edition${NC}"
    echo -e "    ${CYAN}•${NC} Added [5] Local Repo Scripts, [6] Service/Docker Check, [7] Ports & Load, and [8] Reset UI"
    echo
    echo -e "  ${PURPLE}[v1.5]${NC} ${GREEN}Multi-Panel Installer Edition${NC}"
    echo -e "    ${CYAN}•${NC} Upgraded [1] Panels into a sub-menu with LP Panels, Pterodactyl, Pelican, PufferPanel & Crafty"
    echo
    echo -e "  ${PURPLE}[v1.4]${NC} ${GREEN}Sub-Menu & Changelog Edition${NC}"
    echo -e "    ${CYAN}•${NC} Added Extra Options sub-menu [8] and interactive Changelog viewer [C]"
    echo
    echo -e "  ${PURPLE}[v1.3]${NC} ${GREEN}Cyber Shimmer & Auto-Update Edition${NC}"
    echo -e "    ${CYAN}•${NC} Added two-pass color shimmer sweep on the ASCII logo & module launch burst"
    echo
    echo -e "  ${PURPLE}[v1.2]${NC} ${GREEN}Auto-Update & Neon Pulse Edition${NC}"
    echo -e "    ${CYAN}•${NC} Added GitHub auto-update on startup and [U] menu shortcut"
    echo
    echo -e "  ${PURPLE}[v1.1]${NC} ${GREEN}Animated Edition${NC}"
    echo -e "    ${CYAN}•${NC} Added boot sequence, color-coded CPU/RAM/Disk bars, and safer script runner"
    echo
    echo -e "  ${PURPLE}[v1.0]${NC} ${GRAY}Initial LightingPlays Deployment Toolkit release${NC}"

    pause_return
}

# ----------------------------------------------------------
# Helper: Typing Animation
# ----------------------------------------------------------
type_text() {
    local text="$1"
    local delay="${2:-0.015}"
    if [[ "$FAST_MODE" == "true" ]]; then
        echo "$text"
        return
    fi
    for (( i=0; i<${#text}; i++ )); do
        printf "%s" "${text:$i:1}"
        sleep "$delay"
    done
    echo
}

# ----------------------------------------------------------
# Helper: Visual Percentage Bar (0-100)
# ----------------------------------------------------------
draw_bar() {
    local pct="$1"
    local width=11
    [[ "$pct" -lt 0 ]] && pct=0
    [[ "$pct" -gt 100 ]] && pct=100

    local filled=$(( pct * width / 100 ))
    local empty=$(( width - filled ))
    local color="$GREEN"

    if [[ "$pct" -ge 85 ]]; then
        color="$RED"
    elif [[ "$pct" -ge 60 ]]; then
        color="$YELLOW"
    fi

    printf "${color}["
    for ((i=0; i<filled; i++)); do
        printf "▰"
    done
    for ((i=0; i<empty; i++)); do
        printf "▱"
    done
    printf "] ${WHITE}%3d%%${NC}" "$pct"
}

# ----------------------------------------------------------
# Helper: Spinner While Running a Task
# ----------------------------------------------------------
run_with_spinner() {
    local label="$1"
    shift
    local spin='⣾⣽⣻⢿⡿⣟⣯⣷'
    local i=0

    "$@" &
    local pid=$!

    if [[ "$FAST_MODE" == "true" ]]; then
        wait "$pid"
        return $?
    fi

    while kill -0 "$pid" 2>/dev/null; do
        local c="${spin:i++%${#spin}:1}"
        printf "\r  ${CYAN}%s${NC} %s" "$c" "$label"
        sleep 0.08
    done

    wait "$pid"
    local code=$?
    printf "\r\033[K"
    return $code
}

# ----------------------------------------------------------
# Helper: Launch Burst Animation
# ----------------------------------------------------------
launch_burst() {
    local name="$1"
    if [[ "$FAST_MODE" == "true" ]]; then
        return
    fi
    local frames=("⚡" "✦" "⚡" "✦")
    for f in "${frames[@]}"; do
        printf "\r  ${PURPLE}%s${NC} ${CYAN}Deploying module:${NC} ${WHITE}%s${NC}..." "$f" "$name"
        sleep 0.12
    done
    printf "\r\033[K"
}

# ----------------------------------------------------------
# Helper: Pause Before Returning to Menu
# ----------------------------------------------------------
pause_return() {
    echo
    echo -ne "  ${GRAY}Press [Enter] to continue...${NC}"
    read -r
}

# ----------------------------------------------------------
# Helper: Run Remote Script Safely
# ----------------------------------------------------------
run_remote_script() {
    local title="$1"
    local url="$2"

    echo
    launch_burst "$title"
    echo -e "${CYAN}  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "  ${YELLOW}⚡ Launching:${NC} ${WHITE}$title${NC}"
    echo -e "${CYAN}  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

    if ! command -v curl >/dev/null 2>&1; then
        echo -e "  ${RED}✘ Error: 'curl' is not installed on this system.${NC}"
        pause_return
        return 1
    fi

    bash <(curl -fsSL "$url")
    local status=$?

    if [[ $status -eq 0 ]]; then
        echo -e "  ${GREEN}✔ Completed: $title${NC}"
    else
        echo -e "  ${RED}✘ Exited with status ($status): $title${NC}"
    fi
    pause_return
}

# ----------------------------------------------------------
# Helper: Run Local Repo Script
# ----------------------------------------------------------
run_local_script() {
    local label="$1"
    local rel_path="$2"
    local full_path="$REPO_DIR/$rel_path"

    if [[ ! -f "$full_path" ]]; then
        echo -e "\n  ${RED}✘ Local script not found: $rel_path${NC}"
        pause_return
        return 1
    fi

    echo
    launch_burst "$label"
    echo -e "  ${YELLOW}⚡ Running local script:${NC} ${WHITE}$rel_path${NC}"
    bash "$full_path"
    pause_return
}

# ----------------------------------------------------------
# Panels Sub-Menu
# ----------------------------------------------------------
panels_submenu() {
    while true; do
        clear
        echo
        echo -e "${PURPLE}  ╔══════════════════════════════════════════════════╗${NC}"
        echo -e "${PURPLE}  ║${NC}         ${CYAN}⚡ LP INSTALLER - PANEL INSTALLERS ⚡${NC}         ${PURPLE}║${NC}"
        echo -e "${PURPLE}  ╚══════════════════════════════════════════════════╝${NC}"
        echo

        echo -e "  ${CYAN}╔════════════════════════════════╦════════════════════════════════╗${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[1]${NC} ${WHITE}LP Panels (Official)${NC}       ${CYAN}║${NC} ${PURPLE}[4]${NC} ${WHITE}PufferPanel${NC}                ${CYAN}║${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[2]${NC} ${WHITE}Pterodactyl Panel${NC}          ${CYAN}║${NC} ${PURPLE}[5]${NC} ${WHITE}Crafty Controller${NC}          ${CYAN}║${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[3]${NC} ${WHITE}Pelican Panel${NC}              ${CYAN}║${NC} ${RED}[0]${NC} ${WHITE}Back to Main Menu${NC}          ${CYAN}║${NC}"
        echo -e "  ${CYAN}╚════════════════════════════════╩════════════════════════════════╝${NC}"
        echo
        echo -ne "  ${CYAN}Select Panel Installer ➜ ${NC}"
        read -r p_opt

        case "$p_opt" in
            1)
                run_remote_script "LP Panels" "https://raw.githubusercontent.com/node2ws-glitch/LPINSTALLER/main/panels.sh"
                ;;
            2)
                echo
                launch_burst "Pterodactyl Panel"
                echo -e "  ${YELLOW}⚡ Launching Pterodactyl Installer...${NC}"
                bash <(curl -fsSL https://pterodactyl-installer.se)
                pause_return
                ;;
            3)
                echo
                launch_burst "Pelican Panel"
                echo -e "  ${YELLOW}⚡ Launching Pelican Panel Setup...${NC}"
                bash <(curl -fsSL https://pelican.sh/install.sh)
                pause_return
                ;;
            4)
                echo
                launch_burst "PufferPanel"
                echo -e "  ${YELLOW}⚡ Launching PufferPanel Installer...${NC}"
                curl -s https://packagecloud.io/install/repositories/pufferpanel/pufferpanel/script.deb.sh | sudo bash
                sudo apt-get install -y pufferpanel
                pause_return
                ;;
            5)
                echo
                launch_burst "Crafty Controller"
                echo -e "  ${YELLOW}⚡ Launching Crafty Controller 4 Installer...${NC}"
                git clone https://gitlab.com/crafty-controller/crafty-4.git /tmp/lp_crafty4 && cd /tmp/lp_crafty4 && sudo ./install_crafty.sh
                pause_return
                ;;
            0)
                return
                ;;
            *)
                echo -e "\n  ${RED}✘ Invalid option '$p_opt'.${NC}"
                sleep 0.9
                ;;
        esac
    done
}

# ----------------------------------------------------------
# Local Repo Scripts Sub-Menu
# ----------------------------------------------------------
local_scripts_submenu() {
    while true; do
        clear
        echo
        echo -e "${PURPLE}  ╔══════════════════════════════════════════════════╗${NC}"
        echo -e "${PURPLE}  ║${NC}         ${CYAN}⚡ LOCAL REPO SCRIPTS RUNNER ⚡${NC}            ${PURPLE}║${NC}"
        echo -e "${PURPLE}  ╚══════════════════════════════════════════════════╝${NC}"
        echo

        echo -e "  ${CYAN}╔════════════════════════════════╦════════════════════════════════╗${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[1]${NC} ${WHITE}panel/ptero.sh${NC}             ${CYAN}║${NC} ${PURPLE}[3]${NC} ${WHITE}vm.sh${NC}                        ${CYAN}║${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[2]${NC} ${WHITE}panels.sh${NC}                  ${CYAN}║${NC} ${PURPLE}[4]${NC} ${WHITE}vpspanes.sh${NC}                  ${CYAN}║${NC}"
        echo -e "  ${CYAN}╚════════════════════════════════╩════════════════════════════════╝${NC}"
        echo -e "  ${RED}[0] Back to Extra Options${NC}"
        echo
        echo -ne "  ${CYAN}Select Local Script ➜ ${NC}"
        read -r l_opt

        case "$l_opt" in
            1) run_local_script "Ptero Script" "panel/ptero.sh" ;;
            2) run_local_script "Panels Script" "panels.sh" ;;
            3) run_local_script "VM Script" "vm.sh" ;;
            4) run_local_script "VPS Panels Script" "vpspanes.sh" ;;
            0) return ;;
            *) echo -e "\n  ${RED}✘ Invalid option '$l_opt'.${NC}"; sleep 0.9 ;;
        esac
    done
}

# ----------------------------------------------------------
# Extra Options Sub-Menu
# ----------------------------------------------------------
extra_submenu() {
    while true; do
        clear
        echo
        echo -e "${PURPLE}  ╔══════════════════════════════════════════════════╗${NC}"
        echo -e "${PURPLE}  ║${NC}           ${CYAN}⚡ LP INSTALLER - EXTRA OPTIONS ⚡${NC}          ${PURPLE}║${NC}"
        echo -e "${PURPLE}  ╚══════════════════════════════════════════════════╝${NC}"
        echo

        local mode_label
        if [[ "$FAST_MODE" == "true" ]]; then
            mode_label="${GREEN}ON (Instant)${NC}"
        else
            mode_label="${YELLOW}OFF (Animated)${NC}"
        fi

        echo -e "  ${CYAN}╔════════════════════════════════╦════════════════════════════════╗${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[1]${NC} ${WHITE}System & IP Info${NC}           ${CYAN}║${NC} ${PURPLE}[5]${NC} ${WHITE}Local Repo Scripts${NC}         ${CYAN}║${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[2]${NC} ${WHITE}GitHub Connectivity Test${NC}   ${CYAN}║${NC} ${PURPLE}[6]${NC} ${WHITE}Docker & Service Check${NC}     ${CYAN}║${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[3]${NC} ${WHITE}Fast Mode:${NC} $mode_label  ${CYAN}║${NC} ${PURPLE}[7]${NC} ${WHITE}Ports & Load Peek${NC}          ${CYAN}║${NC}"
        echo -e "  ${CYAN}║${NC} ${PURPLE}[4]${NC} ${WHITE}Clear Temp Files${NC}           ${CYAN}║${NC} ${PURPLE}[8]${NC} ${WHITE}Reset UI Defaults${NC}          ${CYAN}║${NC}"
        echo -e "  ${CYAN}╚════════════════════════════════╩════════════════════════════════╝${NC}"
        echo -e "  ${RED}[0] Back to Main Menu${NC}"
        echo
        echo -ne "  ${CYAN}Select Extra Option ➜ ${NC}"
        read -r sub_opt

        case "$sub_opt" in
            1)
                echo
                echo -e "  ${YELLOW}⚡ Host & Network Diagnostics${NC}"
                echo -e "  ${WHITE}Hostname :${NC} ${CYAN}$(hostname 2>/dev/null || echo unknown)${NC}"
                echo -e "  ${WHITE}Kernel   :${NC} ${GRAY}$(uname -r 2>/dev/null || echo unknown)${NC}"
                echo -e "  ${WHITE}Arch     :${NC} ${GRAY}$(uname -m 2>/dev/null || echo unknown)${NC}"
                local ip_addr
                ip_addr="$(hostname -I 2>/dev/null | awk '{print $1}')"
                [[ -z "$ip_addr" ]] && ip_addr="N/A"
                echo -e "  ${WHITE}Local IP :${NC} ${GREEN}$ip_addr${NC}"
                echo -e "  ${WHITE}Disk (/) :${NC} ${GRAY}$(df -h / 2>/dev/null | awk 'NR==2 {print $3 " / " $2 " (" $5 ")"}')${NC}"
                pause_return
                ;;
            2)
                echo
                if ! command -v curl >/dev/null 2>&1; then
                    echo -e "  ${RED}✘ curl is not installed.${NC}"
                else
                    if run_with_spinner "Testing connection to raw.githubusercontent.com..." \
                        curl -fsI --max-time 6 "https://raw.githubusercontent.com" >/dev/null; then
                        echo -e "  ${GREEN}✔ GitHub raw server is reachable!${NC}"
                    else
                        echo -e "  ${RED}✘ Unable to reach GitHub raw server.${NC}"
                    fi
                fi
                pause_return
                ;;
            3)
                if [[ "$FAST_MODE" == "true" ]]; then
                    FAST_MODE=false
                    echo -e "\n  ${YELLOW}⚡ Fast Mode disabled (animations enabled).${NC}"
                else
                    FAST_MODE=true
                    echo -e "\n  ${GREEN}⚡ Fast Mode enabled (instant UI transitions).${NC}"
                fi
                sleep 0.9
                ;;
            4)
                echo
                run_with_spinner "Cleaning temporary LP Installer files..." \
                    rm -rf /tmp/lp_installer_* /tmp/lp_crafty4 2>/dev/null
                echo -e "  ${GREEN}✔ Temporary files cleaned.${NC}"
                pause_return
                ;;
            5)
                local_scripts_submenu
                ;;
            6)
                echo
                echo -e "  ${YELLOW}⚡ Service & Runtime Status${NC}"
                for svc in docker nginx postgresql mysql redis-server; do
                    if command -v "$svc" >/dev/null 2>&1; then
                        if pgrep -x "$svc" >/dev/null 2>&1 || systemctl is-active --quiet "$svc" 2>/dev/null; then
                            echo -e "  ${GREEN}●${NC} ${WHITE}${svc}:${NC} ${GREEN}installed / running${NC}"
                        else
                            echo -e "  ${YELLOW}●${NC} ${WHITE}${svc}:${NC} ${GRAY}installed (stopped)${NC}"
                        fi
                    else
                        echo -e "  ${GRAY}○ ${svc}: not installed${NC}"
                    fi
                done
                pause_return
                ;;
            7)
                echo
                echo -e "  ${YELLOW}⚡ Load Average & Listening Ports${NC}"
                local load_avg
                load_avg="$(uptime 2>/dev/null | awk -F'load average:' '{print $2}' | xargs)"
                [[ -z "$load_avg" ]] && load_avg="N/A"
                echo -e "  ${WHITE}Load Avg :${NC} ${CYAN}$load_avg${NC}"
                if command -v ss >/dev/null 2>&1; then
                    echo -e "  ${WHITE}Ports    :${NC}"
                    ss -tulpn 2>/dev/null | awk 'NR>1 {print "    " $1 " " $5}' | head -n 10
                elif command -v netstat >/dev/null 2>&1; then
                    echo -e "  ${WHITE}Ports    :${NC}"
                    netstat -tulpn 2>/dev/null | awk 'NR>2 {print "    " $1 " " $4}' | head -n 10
                else
                    echo -e "  ${GRAY}  No ss/netstat tool found.${NC}"
                fi
                pause_return
                ;;
            8)
                FAST_MODE=false
                echo -e "\n  ${GREEN}✔ Reset UI settings to default (Animated mode).${NC}"
                sleep 0.9
                ;;
            0)
                return
                ;;
            *)
                echo -e "\n  ${RED}✘ Invalid option '$sub_opt'.${NC}"
                sleep 0.9
                ;;
        esac
    done
}

# ----------------------------------------------------------
# Auto-Update From GitHub
# ----------------------------------------------------------
check_and_update() {
    local interactive="${1:-false}"

    if [[ "$interactive" == "true" ]]; then
        echo
        echo -e "${CYAN}  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "  ${YELLOW}⚡ LP INSTALLER AUTO-UPDATER${NC} ${GRAY}(Current: $VERSION)${NC}"
        echo -e "${CYAN}  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    fi

    if ! command -v curl >/dev/null 2>&1; then
        if [[ "$interactive" == "true" ]]; then
            echo -e "  ${RED}✘ 'curl' not found. Cannot check for updates.${NC}"
            pause_return
        fi
        return 1
    fi

    local tmp_file
    tmp_file="$(mktemp /tmp/lp_installer_XXXXXX)"

    if [[ "$interactive" == "true" ]]; then
        run_with_spinner "Connecting to GitHub & fetching latest release..." \
            curl -fsSL --max-time 10 "$INSTALLER_URL" -o "$tmp_file"
        local dl_status=$?
    else
        curl -fsSL --max-time 6 "$INSTALLER_URL" -o "$tmp_file" >/dev/null 2>&1
        local dl_status=$?
    fi

    if [[ $dl_status -ne 0 || ! -s "$tmp_file" ]]; then
        rm -f "$tmp_file"
        if [[ "$interactive" == "true" ]]; then
            echo -e "  ${RED}✘ Could not reach GitHub update server.${NC}"
            pause_return
        fi
        return 1
    fi

    if ! head -n 1 "$tmp_file" | grep -qE '^#!/bin/(ba)?sh'; then
        rm -f "$tmp_file"
        if [[ "$interactive" == "true" ]]; then
            echo -e "  ${RED}✘ Downloaded file is not a valid shell script.${NC}"
            pause_return
        fi
        return 1
    fi

    local remote_ver
    remote_ver="$(grep -m1 '^VERSION=' "$tmp_file" | cut -d'"' -f2)"
    [[ -z "$remote_ver" ]] && remote_ver="latest"

    if [[ -f "$SCRIPT_PATH" ]] && cmp -s "$tmp_file" "$SCRIPT_PATH"; then
        rm -f "$tmp_file"
        if [[ "$interactive" == "true" ]]; then
            echo -e "  ${GREEN}✔ You are already running the latest version ($VERSION).${NC}"
            pause_return
        fi
        return 0
    fi

    if [[ "$interactive" == "false" ]]; then
        echo
        echo -e "  ${YELLOW}⚡ New update available (${WHITE}$remote_ver${YELLOW})!${NC}"
        echo -ne "  ${CYAN}Install update now? [Y/n]: ${NC}"
        read -r reply
        if [[ "$reply" =~ ^[Nn]$ ]]; then
            rm -f "$tmp_file"
            echo -e "  ${GRAY}Skipped update for now.${NC}"
            sleep 0.8
            return 0
        fi
    fi

    chmod +x "$tmp_file"
    if cp "$tmp_file" "$SCRIPT_PATH" 2>/dev/null; then
        rm -f "$tmp_file"
        echo
        printf "  ${GREEN}Applying update ($remote_ver): ${NC}"
        for i in {1..24}; do
            printf "${CYAN}█${NC}"
            [[ "$FAST_MODE" != "true" ]] && sleep 0.015
        done
        echo -e " ${GREEN}DONE!${NC}"
        echo -e "  ${GREEN}✔ Updated successfully! Restarting LP Installer...${NC}"
        sleep 1
        exec bash "$SCRIPT_PATH"
    else
        rm -f "$tmp_file"
        echo -e "  ${RED}✘ Failed to overwrite '$SCRIPT_PATH' (check permissions / sudo).${NC}"
        pause_return
        return 1
    fi
}

# ----------------------------------------------------------
# Loading Animation
# ----------------------------------------------------------
loading() {
    clear
    echo
    echo -e "${PURPLE}  ╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${PURPLE}  ║${NC}       ${CYAN}⚡ LIGHTINGPLAYS ENGINE BOOT SEQUENCE ⚡${NC}      ${PURPLE}║${NC}"
    echo -e "${PURPLE}  ╚══════════════════════════════════════════════════╝${NC}"
    echo

    local steps=(
        "Initializing neon terminal renderer..."
        "Scanning host CPU, RAM & storage telemetry..."
        "Verifying GitHub update channel..."
        "Arming deployment modules..."
    )

    for step in "${steps[@]}"; do
        run_with_spinner "$step" sleep 0.22
        echo -e "  ${GREEN}✔${NC} ${GRAY}$step${NC}"
    done

    echo
    printf "  ${CYAN}System Ready: ${NC}"
    for i in {1..30}; do
        if (( i <= 10 )); then
            printf "${PURPLE}▰${NC}"
        elif (( i <= 20 )); then
            printf "${CYAN}▰${NC}"
        else
            printf "${GREEN}▰${NC}"
        fi
        [[ "$FAST_MODE" != "true" ]] && sleep 0.01
    done
    echo -e " ${GREEN}100%${NC}"
    [[ "$FAST_MODE" != "true" ]] && sleep 0.2
}

# ----------------------------------------------------------
# System Info
# ----------------------------------------------------------
system_info() {
    CPU=$(top -bn1 2>/dev/null | awk -F'[, ]+' '/Cpu\(s\)/ {print int($2 + $4); exit}')
    [[ -z "$CPU" ]] && CPU=0

    RAM=$(free 2>/dev/null | awk '/Mem:/ {printf("%.0f"), ($3/$2) * 100}')
    [[ -z "$RAM" ]] && RAM=0

    DISK_PCT=$(df -P / 2>/dev/null | awk 'NR==2 {gsub("%",""); print $5}')
    [[ -z "$DISK_PCT" ]] && DISK_PCT=0

    UPTIME=$(uptime -p 2>/dev/null | sed 's/^up //')
    [[ -z "$UPTIME" ]] && UPTIME="unknown"

    HOST=$(hostname 2>/dev/null || echo "localhost")
    OS_NAME=$(uname -s 2>/dev/null || echo "Linux")
    NOW_TIME=$(date +"%H:%M:%S" 2>/dev/null || echo "--:--:--")
}

# ----------------------------------------------------------
# Animated Logo (with Shimmer Sweep)
# ----------------------------------------------------------
logo() {
    local palette=("$PURPLE" "$CYAN" "$GREEN" "$YELLOW" "$CYAN" "$PURPLE")
    local lines=(
        "  ██╗     ██████╗     ██╗  ███╗   ██╗███████╗████████╗ █████╗ ██╗     ██╗     ███████╗██████╗ "
        "  ██║     ██╔══██╗    ██║  ████╗  ██║██╔════╝╚══██╔══╝██╔══██╗██║     ██║     ██╔════╝██╔══██╗"
        "  ██║     ██████╔╝    ██║  ██╔██╗ ██║███████╗   ██║   ███████║██║     ██║     █████╗  ██████╔╝"
        "  ██║     ██╔═══╝     ██║  ██║╚██╗██║╚════██║   ██║   ██╔══██║██║     ██║     ██╔══╝  ██╔══██╗"
        "  ███████╗██║         ██║  ██║ ╚████║███████║   ██║   ██║  ██║███████╗███████╗███████╗██║  ██║"
        "  ╚══════╝╚═╝         ╚═╝  ╚═╝  ╚═══╝╚══════╝   ╚═╝   ╚═╝  ╚═╝╚══════╝╚══════╝╚══════╝╚═╝  ╚═╝"
    )

    if [[ "$FAST_MODE" != "true" ]]; then
        for pass in 0 1; do
            clear
            echo
            for idx in "${!lines[@]}"; do
                local color_idx=$(( (idx + pass * 2) % ${#palette[@]} ))
                local c="${palette[$color_idx]}"
                echo -e "${c}${lines[$idx]}${NC}"
            done
            sleep 0.07
        done
    else
        clear
        echo
        for idx in "${!lines[@]}"; do
            local c="${palette[$idx]}"
            echo -e "${c}${lines[$idx]}${NC}"
        done
    fi

    echo
    echo -e "  ${YELLOW}⚡ LP ALL-IN-ONE INSTALLER${NC} ${GRAY}•${NC} ${PURPLE}LightingPlays Deployment Toolkit${NC} ${GRAY}[${GREEN}${VERSION}${GRAY}]${NC}"
    echo -e "  ${GRAY}──────────────────────────────────────────────────────────────────────────────────────────${NC}"
    echo
}

# ----------------------------------------------------------
# Menu UI
# ----------------------------------------------------------
menu() {
    system_info
    logo

    echo -e "  ${GREEN}●${NC} ${WHITE}Host:${NC} ${CYAN}$HOST${NC} ${GRAY}($OS_NAME)${NC}   ${WHITE}Uptime:${NC} ${GRAY}$UPTIME${NC}   ${WHITE}Clock:${NC} ${YELLOW}$NOW_TIME${NC}"
    echo -ne "  ${WHITE}CPU  ${NC}"; draw_bar "$CPU"
    echo -ne "  ${WHITE}RAM  ${NC}"; draw_bar "$RAM"
    echo -ne "  ${WHITE}DISK ${NC}"; draw_bar "$DISK_PCT"
    echo
    echo

    echo -e "${CYAN}  ╔════════════════════════════════╦════════════════════════════════╗${NC}"
    echo -e "${CYAN}  ║${NC} ${PURPLE}[1]${NC} ${WHITE}Panels (Sub-Menu)${NC}        ${CYAN}║${NC} ${PURPLE}[5]${NC} ${WHITE}Server Utilities${NC}          ${CYAN}║${NC}"
    echo -e "${CYAN}  ║${NC} ${PURPLE}[2]${NC} ${WHITE}VPS Panels${NC}               ${CYAN}║${NC} ${PURPLE}[6]${NC} ${WHITE}Theme & BluePrints${NC}        ${CYAN}║${NC}"
    echo -e "${CYAN}  ║${NC} ${PURPLE}[3]${NC} ${WHITE}Dashboards${NC} ${YELLOW}(Soon)${NC}        ${CYAN}║${NC} ${PURPLE}[7]${NC} ${WHITE}VPS Edit LPRO${NC}             ${CYAN}║${NC}"
    echo -e "${CYAN}  ║${NC} ${PURPLE}[4]${NC} ${WHITE}Virtualization${NC}           ${CYAN}║${NC} ${PURPLE}[8]${NC} ${WHITE}Extra Options (Sub-Menu)${NC}  ${CYAN}║${NC}"
    echo -e "${CYAN}  ╚════════════════════════════════╩════════════════════════════════╝${NC}"
    echo -e "  ${GREEN}[U] Check Updates${NC}   ${BLUE}[C] Changelog${NC}   ${RED}[0] Exit Installer${NC}"
    echo
    echo -ne "  ${CYAN}Select Option ➜ ${NC}"
}

# ----------------------------------------------------------
# Exit Animation
# ----------------------------------------------------------
exit_anim() {
    echo
    if [[ "$FAST_MODE" != "true" ]]; then
        local frames=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
        for i in {1..10}; do
            printf "\r  ${RED}%s Terminating LP Installer session...${NC}" "${frames[$((i % ${#frames[@]}))]}"
            sleep 0.07
        done
        printf "\r\033[K"
    fi
    type_text "  ⚡ Goodbye! Catch you on LightingPlays." 0.018
    echo
}

# ----------------------------------------------------------
# Startup Sequence
# ----------------------------------------------------------
loading
check_and_update "false"

# ----------------------------------------------------------
# Controller
# ----------------------------------------------------------
while true; do
    menu
    read -r opt

    case "$opt" in
        1)
            panels_submenu
            ;;
        2)
            run_remote_script "VPS Panels" "https://raw.githubusercontent.com/node2ws-glitch/LPINSTALLER/main/vpspanes.sh"
            ;;
        3)
            echo
            echo -e "  ${YELLOW}⚡ Dashboards module is coming soon in a future LP Installer update!${NC}"
            pause_return
            ;;
        4)
            run_remote_script "Virtualization" "https://raw.githubusercontent.com/node2ws-glitch/LPINSTALLER/main/vm.sh"
            ;;
        5)
            run_remote_script "Server Utilities" "https://raw.githubusercontent.com/DreamHost2ws/ExtremLightingCode/main/panel/pterodactyl/tools/run.sh"
            ;;
        6)
            run_remote_script "Theme & BluePrints" "https://raw.githubusercontent.com/DreamHost2ws/ExtremLightingCode/main/panel/pterodactyl/chang/dev.sh"
            ;;
        7)
            run_remote_script "VPS Edit LPRO" "https://raw.githubusercontent.com/DreamHost2ws/ExtremLightingCode/main/vps-edit/run.sh"
            ;;
        8)
            extra_submenu
            ;;
        u|U)
            check_and_update "true"
            ;;
        c|C)
            show_changelog
            ;;
        0)
            exit_anim
            exit 0
            ;;
        *)
            echo
            echo -e "  ${RED}✘ Invalid option '$opt'. Choose 1–8, U, C, or 0.${NC}"
            sleep 1.1
            ;;
    esac
done
