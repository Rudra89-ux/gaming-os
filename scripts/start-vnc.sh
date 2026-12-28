#!/usr/bin/env bash
set -e

websockify --web=/usr/share/novnc/ \
    0.0.0.0:6080 127.0.0.1:5900
