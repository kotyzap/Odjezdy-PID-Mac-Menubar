#!/bin/sh
# Uninstall or update: stop the running app. Settings in the home folder and the key in the keyring stay.
pkill -f '^/usr/bin/python3 /usr/bin/odjezdy-pid' 2>/dev/null
exit 0
