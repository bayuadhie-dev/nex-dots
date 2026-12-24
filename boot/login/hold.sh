#!/bin/sh
# In place of closing the splash: fill the ball and leave it on the screen, for the login screen to take over.
# Closing it first gives two seconds of black.
plymouth --ping || exit 0
plymouth update --status=nex-ready
sleep 0.4
plymouth deactivate
