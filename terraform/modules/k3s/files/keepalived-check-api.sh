#!/bin/sh
[ "$(curl -sk -m 8 https://127.0.0.1:6443/ping)" = pong ]
