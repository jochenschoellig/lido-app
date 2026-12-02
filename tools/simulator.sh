#!/bin/sh
# Starts the simulated Ospa controller from the API repository on ws://127.0.0.1:56525/user,
# for testing the app's writes without the real installation. Options are passed on, e.g.
#   sh tools/simulator.sh                    winter: pump off
#   sh tools/simulator.sh --summer           pump running, water values changing
#   sh tools/simulator.sh --ignore-writes    never confirms a write (tests the app's timeout)
# Then start the app with the launch argument  -controllerHost 127.0.0.1
# The API repository is expected next to Lido; set OSPA_API_DIR to use another clone.
API_DIR="${OSPA_API_DIR:-$HOME/Developer/Ospa API}"
SIMULATOR="$API_DIR/simulator/ospa_simulator.py"
if [ ! -f "$SIMULATOR" ]; then
    echo "Simulator not found: $SIMULATOR" >&2
    echo "Clone it: git clone https://github.com/jochenschoellig/ospa-compactcontrol-api.git \"$API_DIR\"" >&2
    exit 1
fi
exec python3 -I "$SIMULATOR" "$@"
