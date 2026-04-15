#!/bin/sh
getent passwd kurly &>/dev/null || useradd -r -s /sbin/nologin -d /dev/null -c "kurly-kurly service" kurly
