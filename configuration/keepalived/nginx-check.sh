#!/bin/bash
# Query the local Nginx instance directly, not the VIP
curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1 >/dev/null 2>&1
if [ $? -ne 0 ]; then
    exit 1
fi
