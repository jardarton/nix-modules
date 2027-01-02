# shellcheck shell=bash
# Points the shell commands of an agent session at the session's private screen.
# Adapted from t3os (https://github.com/pingdotgg/t3os, MIT, see LICENSE).
#
# Claude Code sources this before each command, and Codex through BASH_ENV or
# .zshenv, so it must work in Bash and zsh. Use only builtins, even on repeats.
# A nested agent inherits both session IDs. AGENT_SCREENS_AGENT comes from the
# inner agent's own settings, so use it to pick the inner session ID.
case ${AGENT_SCREENS_AGENT:-} in
  claude) _agent_screens_key=${CLAUDE_CODE_SESSION_ID:-} ;;
  codex) _agent_screens_key=${CODEX_THREAD_ID:-} ;;
  *) _agent_screens_key=${CLAUDE_CODE_SESSION_ID:-${CODEX_THREAD_ID:-}} ;;
esac
if [[ $_agent_screens_key =~ ^[a-zA-Z0-9-]{1,64}$ ]]; then
  _agent_screens_dir=/tmp/agent-screens-$UID
  if [[ -n ${AGENT_SCREENS_SCREEN:-} && ${DISPLAY:-} == "${AGENT_SCREENS_SCREEN#* }" &&
    ${AGENT_SCREENS_SCREEN% *} != "$_agent_screens_key" ]]; then
    unset DISPLAY # inherited from the outer agent, not set explicitly
  fi
  # Every account can write to /tmp. Trust a screen only in this user's own folder.
  if [[ -O $_agent_screens_dir && ! -L $_agent_screens_dir &&
    -r $_agent_screens_dir/by-key/$_agent_screens_key ]] &&
    read -r _agent_screens_display <"$_agent_screens_dir/by-key/$_agent_screens_key" &&
    # Only once per command, so a child shell keeps `env -u DISPLAY` and xvfb-run.
    [[ ${AGENT_SCREENS_SCREEN:-} != "$_agent_screens_key $_agent_screens_display" ]] &&
    [[ $_agent_screens_display =~ ^:1[0-9][0-9]$ && -S /tmp/.X11-unix/X${_agent_screens_display#:} ]]; then
    # This replaces an inherited DISPLAY too: the host can have a real desktop,
    # and a session that asked for a screen must not open apps there.
    export DISPLAY="$_agent_screens_display" AGENT_SCREENS_SCREEN="$_agent_screens_key $_agent_screens_display"
    # Keep toolkits off a real Wayland desktop. Same list as X11_ENV in agent-screens.py.
    export WAYLAND_DISPLAY="" NIXOS_OZONE_WL="" XDG_SESSION_TYPE=x11 GDK_BACKEND=x11 \
      QT_QPA_PLATFORM=xcb SDL_VIDEODRIVER=x11 MOZ_ENABLE_WAYLAND=0
  fi
fi
unset _agent_screens_key _agent_screens_display _agent_screens_dir
