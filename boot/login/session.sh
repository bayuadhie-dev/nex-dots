#!/bin/sh
# your desktop, with its console output in a file and not on the screen
exec "$@" >"${XDG_RUNTIME_DIR:-/tmp}/session.log" 2>&1
