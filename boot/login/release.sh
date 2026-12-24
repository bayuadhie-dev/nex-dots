#!/bin/sh
# Once the login screen has the display (or after ten seconds, whatever happened) the splash can go
log=/run/user/$(id -u greeter)/nex-login.log
for i in $(seq 50); do [ -e "$log" ] && break; sleep 0.2; done
sleep 1
plymouth quit --retain-splash || true
