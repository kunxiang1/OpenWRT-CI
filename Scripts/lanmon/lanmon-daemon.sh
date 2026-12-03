#!/bin/sh
# lanmon 守护进程：每 2 秒采样一次
while true; do
	/usr/bin/lanmon.sh
	sleep 2
done
