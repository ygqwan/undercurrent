#!/bin/zsh
# No arguments: build, install for the current user, and preserve login startup preference.
# --prepare-only DIRECTORY: prepare an offline installation for packaging checks.
set -euo pipefail
cd "${0:A:h}/.."

install_root="$HOME"
prepare_only=false
if [[ $# -eq 2 && "$1" == "--prepare-only" ]]; then
    install_root="${2:A}"
    prepare_only=true
elif [[ $# -ne 0 ]]; then
    print -u2 '用法：zsh start.sh'
    exit 2
fi

if ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
    print -u2 '需要先安装 Apple Xcode Command Line Tools，详见 README.md。'
    exit 1
fi

# Compile before stopping any existing instance.
/bin/zsh ./build.sh
label='com.ygqwan.undercurrent'
legacy_label='local.bytd.DisplayToggle'
app_path="$install_root/Applications/undercurrent.app"
agent_path="$install_root/Library/LaunchAgents/$label.plist"
legacy_agent="$install_root/Library/LaunchAgents/$legacy_label.plist"
startup_enabled=true
if [[ -e "$agent_path.disabled" ]]; then
    startup_enabled=false
    agent_path="$agent_path.disabled"
elif [[ ! -e "$agent_path" && -e "$legacy_agent.disabled" ]]; then
    startup_enabled=false
    agent_path="$agent_path.disabled"
fi
log_path="$install_root/Library/Logs/undercurrent.log"
domain="gui/$(/usr/bin/id -u)"

if [[ -e "$app_path" ]]; then
    existing_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app_path/Contents/Info.plist" 2>/dev/null || true)
    if [[ "$existing_id" != "$label" ]]; then
        print -u2 "目标位置有其他应用，未覆盖：$app_path"
        exit 1
    fi
fi

work_dir=$(/usr/bin/mktemp -d -t undercurrent-start)
trap '/bin/rm -rf "$work_dir"' EXIT
new_agent="$work_dir/$label.plist"
state_path="$install_root/Library/Application Support/undercurrent/status.json"
saved_state=''
/usr/bin/plutil -create xml1 "$new_agent"
/usr/bin/plutil -insert Label -string "$label" "$new_agent"
/usr/bin/plutil -insert ProgramArguments -array "$new_agent"
/usr/bin/plutil -insert ProgramArguments.0 -string "$app_path/Contents/MacOS/undercurrent" "$new_agent"
/usr/bin/plutil -insert RunAtLoad -bool true "$new_agent"
/usr/bin/plutil -insert KeepAlive -dictionary "$new_agent"
/usr/bin/plutil -insert KeepAlive.SuccessfulExit -bool false "$new_agent"
/usr/bin/plutil -insert LimitLoadToSessionType -string Aqua "$new_agent"
/usr/bin/plutil -insert ProcessType -string Interactive "$new_agent"
/usr/bin/plutil -insert StandardOutPath -string "$log_path" "$new_agent"
/usr/bin/plutil -insert StandardErrorPath -string "$log_path" "$new_agent"
/usr/bin/plutil -lint "$new_agent"

if [[ "$prepare_only" == false ]]; then
    # Do not proceed in a non-GUI/SSH-only session.
    /bin/launchctl print "$domain" >/dev/null
    previous_pid=$(/usr/bin/plutil -extract pid raw "$state_path" 2>/dev/null || true)
    previous_ready=$(/usr/bin/plutil -extract ready raw "$state_path" 2>/dev/null || true)
    if [[ "$previous_ready" == true && "$previous_pid" == <-> ]] && /bin/kill -0 "$previous_pid" 2>/dev/null; then
        saved_state="$work_dir/previous-status.json"
        /bin/cp "$state_path" "$saved_state"
    fi
    if /bin/launchctl print "$domain/$legacy_label" >/dev/null 2>&1; then
        /bin/launchctl bootout "$domain/$legacy_label"
    fi
    if /bin/launchctl print "$domain/$label" >/dev/null 2>&1; then
        /bin/launchctl bootout "$domain/$label"
    fi
    if [[ "$previous_ready" == true && "$previous_pid" == <-> ]] && /bin/kill -0 "$previous_pid" 2>/dev/null; then
        previous_command=$(/bin/ps -p "$previous_pid" -o comm= 2>/dev/null || true)
        if [[ "$previous_command" == "$app_path/Contents/MacOS/undercurrent" || "$previous_command" == '/Applications/undercurrent.app/Contents/MacOS/undercurrent' ]]; then
            /bin/kill -TERM "$previous_pid" 2>/dev/null || true
        fi
    fi
    # bootout returns before launchd has necessarily finished process cleanup.
    for attempt in {1..30}; do
        if ! /bin/launchctl print "$domain/$label" >/dev/null 2>&1; then
            if [[ "$previous_pid" != <-> ]] || ! /bin/kill -0 "$previous_pid" 2>/dev/null; then
                break
            fi
        fi
        /bin/sleep 0.1
    done
fi

/bin/mkdir -p "${app_path:h}" "${agent_path:h}" "${log_path:h}"
/usr/bin/ditto "$PWD/build/undercurrent.app" "$app_path"
/usr/bin/codesign --verify --strict "$app_path"
/bin/cp "$new_agent" "$agent_path"
/bin/chmod 644 "$agent_path"

if [[ "$prepare_only" == true ]]; then
    print "已准备离线安装目录：$install_root（未启动、未注册登录项）"
    exit 0
fi

bootstrap_path="$agent_path"
if [[ "$startup_enabled" == false ]]; then
    # Explicit bootstrap still requires a .plist path. Use the temporary copy
    # to run this session without restoring a login-discoverable startup file.
    bootstrap_path="$new_agent"
fi
bootstrapped=false
for attempt in {1..5}; do
    if /bin/launchctl bootstrap "$domain" "$bootstrap_path" 2>"$work_dir/bootstrap-error"; then
        bootstrapped=true
        break
    fi
    /bin/sleep 0.2
done
if [[ "$bootstrapped" != true ]]; then
    /bin/cat "$work_dir/bootstrap-error" >&2
    exit 1
fi
# Wait for this LaunchAgent's PID, not an old status file.
for attempt in {1..30}; do
    pid=$(/bin/launchctl list "$label" 2>/dev/null | /usr/bin/awk '/"PID"/ { gsub(/;/, "", $3); print $3 }')
    state_pid=$(/usr/bin/plutil -extract pid raw "$state_path" 2>/dev/null || true)
    if [[ -n "$pid" && "$pid" == "$state_pid" ]]; then
        ready=$(/usr/bin/plutil -extract ready raw "$state_path")
        error_text=$(/usr/bin/plutil -extract error raw "$state_path")
        if [[ "$ready" == true && -z "$error_text" ]]; then
            if [[ -n "$saved_state" ]]; then
                "$app_path/Contents/MacOS/undercurrent" --resume-state "$saved_state"
            fi
            # Preserve the previous application and login configuration outside Applications.
            legacy_dir="$install_root/Library/Application Support/undercurrent/Legacy"
            migration_stamp=$(/bin/date +%Y%m%d-%H%M%S)
            legacy_app="$install_root/Applications/DisplayToggle.app"
            legacy_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$legacy_app/Contents/Info.plist" 2>/dev/null || true)
            if [[ "$legacy_id" == "$legacy_label" ]]; then
                /bin/mkdir -p "$legacy_dir"
                /bin/mv "$legacy_app" "$legacy_dir/$migration_stamp-DisplayToggle.app"
            fi
            for old_agent in "$legacy_agent" "$legacy_agent.disabled"; do
                if [[ -f "$old_agent" ]]; then
                    old_label=$(/usr/libexec/PlistBuddy -c 'Print :Label' "$old_agent" 2>/dev/null || true)
                    if [[ "$old_label" == "$legacy_label" ]]; then
                        /bin/mkdir -p "$legacy_dir"
                        /bin/mv "$old_agent" "$legacy_dir/$migration_stamp-${old_agent:t}"
                    fi
                fi
            done
            print "已启动：通过菜单设置黑屏与保持唤醒会话。"
            if [[ "$startup_enabled" == true ]]; then
                print '已设置登录后自动启动；异常退出会自动拉起。'
            else
                print '已保留关闭开机自启动的设置；当前程序已启动。'
            fi
            print "应用：$app_path"
            exit 0
        fi
        print -u2 "应用已启动，但初始化异常：$error_text"
        print -u2 "请查看日志：$log_path"
        exit 1
    fi
    /bin/sleep 0.2
done
print -u2 "启动尚未确认。查看日志：$log_path"
print -u2 '若被系统或企业安全策略阻止，请查看系统提示或联系 IT。'
exit 1
