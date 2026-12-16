# shellcheck shell=bash
# mheci/OS user environment: Android SDK, user-space tools, mise, and Starship

export ANDROID_HOME="${HOME}/Android/Sdk"
export ANDROID_SDK_ROOT="${ANDROID_HOME}"

for _p in \
    "${HOME}/.local/bin" \
    "${HOME}/.cargo/bin" \
    "${ANDROID_HOME}/cmdline-tools/latest/bin" \
    "${ANDROID_HOME}/platform-tools" \
    "${ANDROID_HOME}/emulator"; do
    case ":${PATH}:" in
        *":${_p}:"*) ;;
        *) export PATH="${_p}:${PATH}" ;;
    esac
done
unset _p

# Activate mise, zoxide, & Starship in interactive Bash sessions
if [[ -n "${BASH_VERSION:-}" && $- == *i* ]]; then
    if command -v mise >/dev/null 2>&1; then
        eval "$(mise activate bash)"
    fi
    if command -v zoxide >/dev/null 2>&1; then
        eval "$(zoxide init bash)"
    fi
    if command -v starship >/dev/null 2>&1; then
        eval "$(starship init bash)"
    fi
fi
